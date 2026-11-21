#!/usr/bin/env bash
# land.sh — subteams-land: put a worktree branch onto the target branch with the
# suites green on EXACTLY the tree that lands (IMPL-PLAN 1.51.0 §5.2 as amended by §11).
# Entry point: bin/subteams-land.
#
#   subteams-land [--into <branch>] [--timeout N] [--justify "<reason>"]
#   subteams-land --prune --dry-run [--into <branch>]
#
# Target: --into, else $CLAUDE_SUBTEAMS_LAND_TARGET, else main (refs/heads/<name>). The
# main checkout (first entry of `git worktree list`) must have it checked out.
#
# Sequence (one attempt; up to 5 attempts, then exit 11):
#   0. journal $GITDIR/subteams-land.json written atomically BEFORE the rebase: branch,
#      target, original tip, whitespace-preserving fingerprint of the branch diff
#      (`git patch-id --verbatim`), conflicts, the sticky "fresh agent receipts
#      required" verdict; kept until a successful land;
#   1. rebase onto the target WITHOUT locks (conflict -> exit 10, resolve in your
#      worktree). The candidate is pinned right after it: ONTO (= M0) and the tip OID;
#      the detector, the fingerprint, the suites and the merge parents all use them;
#   2. test-weakening detector on ONTO..tip (scripts/check-test-weakening.sh; a change of
#      the test contract block or of a suite's runner is a finding) -> 14 without a
#      justification;
#   3. under `coord.sh gate-lock` (a separate invocation of this script, `__locked`):
#      target still M0 and an ancestor of the tip, else 20 = retry (the gate lock is
#      released before the next rebase). Required suites come from M0: its contract, or
#      — without one — discovery resolved AT M0; plus the branch's own auto suites. Only
#      suites without a green receipt for exactly this content (receipt checked against
#      the M0 suite's paths, no deletion filter) run. Agent receipts (tc_requirements
#      against M0) only when the fingerprint changed in the rebase. The worktree HEAD is
#      re-checked == the pinned tip before commit-tree; C = commit-tree T -p M0 -p tip;
#   4. under `coord.sh commit-lock` (`__ff`, bounded wait: LAND_COMMIT_LOCK_TIMEOUT,
#      default 300 s -> 75), in the main checkout: target checked out, no staged changes,
#      no git operation in progress (else 13); target ref re-read == M0 (else 20 =
#      retry); `merge --ff-only --no-overwrite-ignore --no-autostash --no-squash` with
#      branch.<target>.mergeOptions neutralised. A refusal with the ref unchanged -> 13;
#      with the ref moved and none of the M0..C files changed in the main checkout ->
#      20 (retry); with such files changed -> loud 13 naming them (recorded in the
#      journal: a partial application cannot be ruled out). C must be in the ref's history;
#   5. own branch fast-forwarded to C; report.
# Never `reset --hard`, never removes a worktree. Bot commits to the target outside the
# locks are expected: they cost a retry.
#
# Residual risks (owner decisions, plan §11 / fix round 1.51):
#   - an unchanged fingerprint skips the agent-receipt check: commits made in the branch
#     outside the PreToolUse gate (plain git in a terminal, scripts) land without agent
#     receipts. The suites always run or are receipt-verified for this exact content;
#   - suites run in the caller's worktree (no private materialization: cost). gate-lock
#     serializes lands, HEAD and the tree are re-checked before and after the suites;
#     ignored files in the worktree are part of what the suites see;
#   - a commit landing on the target in the instant between the re-read and the ff makes
#     ff-only refuse; land then retries (20) or stops loud (13), the ref never moves to a
#     tree that was not tested.
#
# Exit codes: 0 landed / nothing to land · 2/64 usage · 10 rebase conflict · 11 target
# busy (moved on every attempt) · 12 suites red / nothing to check / tree changed · 13
# fast-forward refused (main checkout) · 14 test weakening without justification · 15
# contract requirements (agent receipts) missing · 16 preflight · 75 lock wait timeout ·
# 1 internal.
#
# Test hooks (honoured ONLY with LAND_TEST_MODE=1): LAND_TEST_HOOK=<script> is run
# synchronously at named points (argument = point name; LAND_ATTEMPT in env).
# Lines tagged `# mut:Mn` are the ones scripts/test-land.sh mutates (negative control).
set -u
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY CDPATH

SELF="${BASH_SOURCE[0]}"
SCRIPT_DIR=$(cd "$(dirname "$SELF")" && pwd) || exit 1
SELF="$SCRIPT_DIR/$(basename "$SELF")"
# shellcheck source=scripts/lib-testclass.sh
. "$SCRIPT_DIR/lib-testclass.sh" || { echo "[subteams-land] cannot load lib-testclass.sh" >&2; exit 1; }
COORD="$SCRIPT_DIR/coord.sh"
TESTS="$SCRIPT_DIR/discover-tests.sh"
WEAK="$SCRIPT_DIR/check-test-weakening.sh"
MAX_ATTEMPTS=5

say() { printf '[subteams-land] %s\n' "$*" >&2; }
die() { local rc="$1"; shift; say "$*"; exit "$rc"; }
_ms() { local t; t=$(date +%s%3N 2>/dev/null); case "$t" in *[!0-9]*|'') echo $(( $(date +%s) * 1000 )) ;; *) echo "$t" ;; esac; }
_tp() { # <point> — test hook, inert outside the harness
  [ "${LAND_TEST_MODE:-}" = 1 ] && [ -n "${LAND_TEST_HOOK:-}" ] || return 0
  bash "$LAND_TEST_HOOK" "$1" >&2 || true
}
# coord.sh is opt-in: with the flag off it exits 0 WITHOUT running the command (R2).
# land always passes the flag itself; the inner phase also leaves a marker (see outer).
_coord() { CLAUDE_SUBTEAMS_MULTI_INSTANCE=1 bash "$COORD" "$@"; }
_oneline() { tr '\n\r\t' '   ' | sed 's/^ *//; s/ *$//' | cut -c1-300; }
# _status <dir> -> porcelain status incl. every untracked file; rc 2 when git fails
_status() { local s; s=$(git -C "$1" status --porcelain --untracked-files=all 2>/dev/null) || return 2; printf '%s' "$s"; }

usage() {
  cat >&2 <<'EOF'
usage: subteams-land [--into <branch>] [--timeout N] [--justify "<reason>"]
       subteams-land --prune --dry-run [--into <branch>]
Run from your linked worktree. Rebases onto the target, runs the suites under gate-lock,
fast-forwards the target to a merge commit with the tested tree. Exit codes: see
scripts/land.sh header (10 conflict, 11 busy, 12 red, 13 ff refused, 14 weakening,
15 agent receipts, 16 preflight, 75 lock wait timeout).
EOF
}

# ----------------------------------------------------------------- inner phases
# Both run as `bash land.sh __locked|__ff` under a coord.sh lock; state comes in
# LAND_* environment variables and goes out through files in $LAND_RUN.

land_ff() { # under commit-lock, operating on the main checkout
  local main="$LAND_MAIN" tref="$LAND_TREF" m0="$LAND_M0" c gd op files cur s touched mrc
  # claim the fast-forward; the outer side claims the same name when its wait times out
  mkdir "$LAND_RUN/ff.claim" 2>/dev/null || exit 75
  c=$(cat "$LAND_RUN/C") || exit 1
  _ms > "$LAND_RUN/commit.acquired"
  _tp ff-start
  if [ "$(git -C "$main" symbolic-ref -q HEAD 2>/dev/null)" != "$tref" ]; then
    say "the main checkout ($main) is not on ${tref#refs/heads/} — nothing moved"; exit 13
  fi
  gd=$(git -C "$main" rev-parse --absolute-git-dir 2>/dev/null) || exit 13
  for op in MERGE_HEAD:merge rebase-merge:rebase rebase-apply:rebase CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert BISECT_LOG:bisect; do
    if [ -e "$gd/${op%%:*}" ]; then
      files=$(git -c core.quotePath=false -C "$main" diff --name-only --diff-filter=U 2>/dev/null | paste -sd' ' -)
      say "a git ${op#*:} is in progress in the main checkout ($main)${files:+ — unmerged: $files} — nothing moved; finish or abort it there, then rerun"
      exit 13
    fi
  done
  files=$(git -c core.quotePath=false -C "$main" diff --cached --name-only 2>/dev/null) || { say "git diff --cached failed in the main checkout — nothing moved"; exit 13; }
  if [ -n "$files" ]; then
    say "the main checkout ($main) has STAGED changes — nothing moved. Staged: $(printf '%s\n' "$files" | head -10 | paste -sd' ' -). Commit or unstage them (their owner decides), then rerun"
    exit 13
  fi
  cur=$(git -C "$main" rev-parse -q --verify "$tref" 2>/dev/null)
  [ "$cur" = "$m0" ] || { say "${tref#refs/heads/} moved while waiting for commit-lock ($m0 -> $cur) — retry"; exit 20; }  # mut:M1
  _tp before-ff
  if [ "$(git -C "$main" symbolic-ref -q HEAD 2>/dev/null)" != "$tref" ]; then
    say "the main checkout ($main) left ${tref#refs/heads/} just before the fast-forward — nothing moved"; exit 13
  fi
  # an interrupt must not stop the fast-forward half-way (ignored signals are inherited by git)
  trap '' INT TERM HUP
  git -C "$main" -c "branch.${tref#refs/heads/}.mergeOptions=" merge --ff-only --no-overwrite-ignore --no-autostash --no-squash -q "$c" >"$LAND_RUN/ff.out" 2>&1; mrc=$?  # mut:M3
  trap - INT TERM HUP
  if [ "$mrc" -ne 0 ]; then
    cur=$(git -C "$main" rev-parse -q --verify "$tref" 2>/dev/null)
    if [ "$cur" = "$m0" ]; then
      say "fast-forward refused in the main checkout ($main) — ${tref#refs/heads/} not moved:"
      sed 's/^/    /' "$LAND_RUN/ff.out" >&2
      exit 13
    fi
    # the ref moved under us: retry, unless files of this merge changed in the main checkout
    touched=$( { git -c core.quotePath=false -C "$main" diff --cached --name-only; git -c core.quotePath=false -C "$main" diff --name-only; } 2>/dev/null \
      | LC_ALL=C sort -u | LC_ALL=C comm -12 - <(git -c core.quotePath=false -C "$main" diff --name-only "$m0" "$c" 2>/dev/null | LC_ALL=C sort -u))
    if [ -z "$touched" ]; then
      say "${tref#refs/heads/} moved during the fast-forward ($m0 -> $cur), nothing applied — retry"; exit 20
    fi
    printf '%s\n' "$touched" > "$LAND_RUN/partial"
    say "LOUD: the fast-forward failed while ${tref#refs/heads/} moved ($m0 -> $cur), and files of this merge are changed in the main checkout ($main): $(printf '%s\n' "$touched" | head -10 | paste -sd' ' -)"
    say "a partial application cannot be ruled out. Inspect them there (git -C '$main' status; git -C '$main' diff), restore what is not someone's work, then rerun subteams-land"
    sed 's/^/    /' "$LAND_RUN/ff.out" >&2
    exit 13
  fi
  if ! git -C "$main" merge-base --is-ancestor "$c" "$tref" 2>/dev/null; then
    say "INTERNAL: after the fast-forward ${tref#refs/heads/} does not contain $c — inspect the main checkout NOW"
    exit 1
  fi
  s=$(cat "$LAND_RUN/ff.out" 2>/dev/null); [ -n "$s" ] && printf '%s\n' "$s" | sed 's/^/    /' >&2
  exit 0
}

# _run_direct <cwd> <cmd> — the one fallback runner (a suite of M0 the branch changed
# or removed): inside the worktree only, environment overrides scrubbed as in
# discover-tests.sh run_one. No receipt.
_run_direct() {
  local dir="$LAND_WT" v
  [ -n "$2" ] || { say "empty suite command — refusing"; return 1; }
  [ "$1" = . ] || dir="$LAND_WT/$1"
  [ -d "$dir" ] && tc_inside_root "$LAND_WT" "$dir" || { say "suite cwd '$1' does not exist or is outside the worktree"; return 1; }
  ( cd "$dir" || exit 1
    while IFS= read -r v; do
      case "$v" in [Nn][Pp][Mm]_[Cc][Oo][Nn][Ff][Ii][Gg]_*) unset "$v" ;; esac
    done < <(compgen -e)
    unset NODE_OPTIONS PYTEST_ADDOPTS CLAUDE_SUBTEAMS_MULTI_INSTANCE
    exec env -u ENV -u SHELLOPTS -u BASHOPTS bash -c "$2" ) </dev/null >&2
}

land_suites() { # -> exit 12 on red / nothing to check; writes $LAND_RUN/suites
  local wt="$LAND_WT" m0="$LAND_M0" t="$LAND_T" cfgT shaT cfgM="" shaM="" hasc=0 mrc n name cmd cwd paths tidx tline rc
  local verified=0 req="" js
  js=$(bash "$TESTS" --root "$wt" config 2>/dev/null) || { say "cannot read the test config of the branch (subteams-tests config)"; exit 12; }
  shaT=$(printf '%s' "$js" | jq -r '.contract_sha // "none"'); cfgT=$(printf '%s' "$js" | jq -c '.config')
  tc_contract_load "$wt" "rev:$m0"; mrc=$?  # mut:M4
  case "$mrc" in
    0) cfgM="$TC_CONTRACT_JSON"; shaM="$TC_CONTRACT_SHA"; hasc=1 ;;
    1|4) js=$(bash "$WEAK" --config-at "$m0" 2>/dev/null) && cfgM=$(printf '%s' "$js" | jq -ce '.config') \
           || { say "cannot resolve the suites discovered at ${LAND_TREF#refs/heads/} ($m0) — refusing"; exit 12; }
         shaM=none ;;
    *) say "the test contract of ${LAND_TREF#refs/heads/} is unreadable (${TC_ERR:-broken}) — fix it there first"; exit 12 ;;
  esac
  printf '%s\n' "$([ "$hasc" -eq 1 ] && printf '%s' "$cfgM")" > "$LAND_RUN/cfgM"; printf '%s\n' "$shaM" > "$LAND_RUN/shaM"
  # required: "<name>\t<T:index|M>" — T = run through subteams-tests with the branch's
  # identical suite (same cmd, cwd AND paths: receipts usable and judged on M0's paths),
  # M = M0's command run directly (renamed / removed / changed in the branch).
  while IFS=$'\037' read -r name cmd cwd paths; do
    [ -n "$name" ] || continue
    tidx=$(printf '%s' "$cfgT" | jq -r --arg n "$name" --arg c "$cmd" --arg w "$cwd" --arg p "$paths" \
      '[.suites[] | [(.name // ""), (.cmd // ""), (.cwd // "."), ((.paths // null) | tojson)]] | map(. == [$n, $c, $w, $p]) | index(true) // empty')
    if [ -n "$tidx" ]; then req="$req$name"$'\t'"T:$tidx"$'\n'; else req="$req$name"$'\tM\n'; fi
  done < <(printf '%s' "$cfgM" | jq -r '.suites[] | select(.run == "auto") | [(.name // ""), (.cmd // ""), (.cwd // "."), ((.paths // null) | tojson)] | join("\u001f")')
  while IFS=$'\037' read -r name tidx; do
    [ -n "$name" ] || continue
    printf '%s' "$req" | cut -f1 | grep -qxF -- "$name" || req="$req$name"$'\t'"T:$tidx"$'\n'
  done < <(printf '%s' "$cfgT" | jq -r '.suites | to_entries[] | select(.value.run == "auto") | [(.value.name // ""), (.key | tostring)] | join("\u001f")')
  if [ -z "$req" ]; then
    if [ "$hasc" -eq 1 ]; then say "nothing to check: the test contract of ${LAND_TREF#refs/heads/} has no run:auto suite — refusing to land unchecked"; exit 12; fi
    say "WARNING: no test contract and no suites discovered — landing without running any suite"
    : > "$LAND_RUN/suites"; return 0
  fi
  tc_groups_load "$cfgT" || { say "cannot read the suites of the branch config"; exit 12; }
  TC__WORK="$LAND_RUN/work"; rm -rf "$TC__WORK"; mkdir -p "$TC__WORK" || exit 1
  tc_receipts_load "$wt" > "$TC__WORK/receipts.jsonl"
  # NO deletion filter: any difference in a suite path between the receipt's tree and T
  # (including a file deleted on the target since) forces a re-run
  TC__DFILTER=0
  TC_UNSTAGED=$'\n\n'
  : > "$LAND_RUN/suites"
  while IFS=$'\t' read -r name n; do
    [ -n "$name" ] || continue
    if [ "$n" != M ]; then
      tidx="${n#T:}"
      tline=$(printf '%s' "$cfgT" | jq -r --argjson i "$tidx" '.suites[$i] | [(.cmd // ""), (.cwd // ".")] | join("\u001f")')
      IFS=$'\037' read -r cmd cwd <<< "$tline"
      [ -n "$cmd" ] || { say "suite $name has an empty command — refusing"; exit 12; }
      TC_SC_OK=0
      tc_suite_check "$wt" "$TC__WORK/receipts.jsonl" "$t" "$tidx" "$shaT" "$(tc_cmd_sha "$cwd" "$cmd")"
      if [ "$TC_SC_OK" -eq 1 ]; then
        verified=$((verified+1)); printf '%s\treceipt\n' "$name" >> "$LAND_RUN/suites"; continue
      fi
      say "suite $name: ${TC_SC_REASON:-no receipt} — running"
      env -u CLAUDE_SUBTEAMS_MULTI_INSTANCE bash "$TESTS" --root "$wt" run "$name" >&2 </dev/null
      rc=$?  # mut:M2
    else
      tline=$(printf '%s' "$cfgM" | jq -r --arg n "$name" '[.suites[] | select(.name == $n)][0] | [(.cmd // ""), (.cwd // ".")] | join("\u001f")')
      IFS=$'\037' read -r cmd cwd <<< "$tline"
      say "suite $name: the branch changed or removed it — running the command of ${LAND_TREF#refs/heads/} (no receipt): $cmd"
      _run_direct "$cwd" "$cmd"
      rc=$?  # mut:M2
    fi
    if [ "$rc" -ne 0 ]; then
      say "suite $name is RED on the tree that would land (exit $rc) — ${LAND_TREF#refs/heads/} not touched. Fix in your worktree, then rerun subteams-land"
      exit 12
    fi
    verified=$((verified+1)); printf '%s\tran\n' "$name" >> "$LAND_RUN/suites"
  done <<< "$req"
  [ "$verified" -gt 0 ] || { say "nothing was checked — refusing to land"; exit 12; }
  return 0
}

land_agents() { # agent receipts against the target's contract, only when the fingerprint changed
  local cfgM shaM miss
  [ "${LAND_FRESH:-0}" = 1 ] || return 0
  cfgM=$(cat "$LAND_RUN/cfgM"); shaM=$(cat "$LAND_RUN/shaM")
  [ -n "$cfgM" ] || return 0
  say "the rebase changed the branch's content fingerprint — agent receipts must cover the new content"
  if ! tc_requirements "$LAND_WT" "$LAND_T" "$LAND_M0" "$cfgM" "$shaM"; then
    say "cannot evaluate the contract requirements: ${TC_ERR:-unknown error} — refusing"; exit 15
  fi
  [ "$TC_REQ_OK" -eq 1 ] && return 0
  # suite lines are land's own business (verified above, possibly with a justified
  # branch command): only the agent requirements decide here
  miss=$(printf '%s\n' "$TC_REQ_MISSING" | grep -v '^suite ' | sed '/^$/d')
  [ -z "$miss" ] && return 0
  say "contract requirements of ${LAND_TREF#refs/heads/} are not met for the tree that would land:"
  printf '%s\n' "$miss" | sed 's/^/  - /' >&2
  say "run the named agent(s) in your worktree on this content, then rerun subteams-land"
  exit 15
}

_wt_unchanged() { # the worktree HEAD is the pinned tip and nothing is modified or untracked
  local s
  [ "$(git rev-parse HEAD 2>/dev/null)" = "$LAND_HEAD" ] || return 1
  s=$(_status "$LAND_WT") || return 1
  [ -z "$s" ]
}

# _commit_locked — commit-lock with a bounded wait. The outer side and land_ff race for
# one mkdir claim: if the wait times out the outer side claims first and land_ff (when
# it finally gets the lock) does nothing.
_commit_locked() {
  local lim="${LAND_COMMIT_LOCK_TIMEOUT:-300}" p rc k=0
  case "$lim" in ''|*[!0-9]*) lim=300 ;; esac
  _coord commit-lock -- bash "$SELF" __ff & p=$!
  while kill -0 "$p" 2>/dev/null; do
    if [ ! -e "$LAND_RUN/ff.claim" ] && [ "$k" -ge $((lim * 10)) ]; then
      if mkdir "$LAND_RUN/ff.claim" 2>/dev/null; then
        kill "$p" 2>/dev/null
        say "commit-lock not acquired within ${lim}s (another commit holds it) — nothing moved"
        return 75
      fi
    fi
    sleep 0.1; k=$((k+1))
  done
  wait "$p"; rc=$?
  return "$rc"
}

land_locked_phase() { # under gate-lock, cwd = the worktree
  local m0 c msg rc t0
  _ms > "$LAND_RUN/gate.acquired"
  _tp locked-start
  m0=$(git rev-parse -q --verify "$LAND_TREF" 2>/dev/null)
  if [ "$m0" != "$LAND_M0" ] || ! git merge-base --is-ancestor "$m0" "$LAND_HEAD" 2>/dev/null; then
    say "${LAND_TREF#refs/heads/} moved while waiting for gate-lock — retry"; exit 20
  fi
  _wt_unchanged || { say "your worktree changed while land was running (HEAD or files) — nothing landed; rerun"; exit 12; }
  export LAND_T; LAND_T=$(git rev-parse "$LAND_HEAD^{tree}")
  land_suites
  if ! _wt_unchanged; then
    say "a suite changed the worktree (HEAD or files) — the tested tree is not what would land; nothing landed (add test artifacts to .gitignore)"
    _status "$LAND_WT" | head -10 | sed 's/^/    /' >&2
    exit 12
  fi
  land_agents
  _tp before-commit-tree
  _wt_unchanged || { say "your worktree changed before the merge commit was made — nothing landed; rerun"; exit 12; }
  msg=$(cat "$LAND_RUN/msg"; printf 'Land-Tested-Tree: %s\n' "$LAND_T")
  c=$(printf '%s\n' "$msg" | git commit-tree "$LAND_T" -p "$m0" -p "$LAND_HEAD") || { say "git commit-tree failed"; exit 1; }
  printf '%s\n' "$c" > "$LAND_RUN/C"
  _tp before-commit-lock
  t0=$(_ms); printf '%s\n' "$t0" > "$LAND_RUN/commit.requested"
  _commit_locked; rc=$?
  case "$rc" in
    0) [ -f "$LAND_RUN/commit.acquired" ] || { say "commit-lock returned 0 but the fast-forward never ran — refusing"; exit 1; }
       : > "$LAND_RUN/done"; exit 0 ;;
    13|20|75) exit "$rc" ;;
    *) say "commit-lock failed (rc $rc)"; exit 1 ;;
  esac
}

# ------------------------------------------------------------------ outer phases

WT=""; GITDIR=""; BRANCH=""; TARGET=""; TREF=""; MAIN=""; STATE=""
INTO=""; TIMEOUT=""; JUSTIFY=""; PRUNE=0; DRY=0

land_target() {
  TARGET="${INTO:-${CLAUDE_SUBTEAMS_LAND_TARGET:-main}}"; TARGET="${TARGET#refs/heads/}"
  git check-ref-format --branch "$TARGET" >/dev/null 2>&1 || die 16 "bad target branch name: $TARGET"
  TREF="refs/heads/$TARGET"
}

land_main_checkout() { # -> MAIN (first entry of `git worktree list`), "" when bare
  local first
  first=$(git worktree list --porcelain 2>/dev/null | sed -n '1,/^$/p')
  MAIN=$(printf '%s\n' "$first" | sed -n 's/^worktree //p' | head -1)
  printf '%s\n' "$first" | grep -qx bare && MAIN=""
  return 0
}

land_preflight() {
  local common op d mgd
  WT=$(git rev-parse --show-toplevel 2>/dev/null) || die 16 "not inside a git repository — subteams-land runs from your linked worktree"
  command -v jq >/dev/null 2>&1 || die 16 "jq is required"
  command -v flock >/dev/null 2>&1 || die 16 "flock is required (coord.sh locks)"
  cd "$WT" || die 16 "cannot enter $WT"
  GITDIR=$(cd "$(git rev-parse --absolute-git-dir)" && pwd -P) || die 16 "cannot resolve the git dir"
  common=$(cd "$(git rev-parse --git-common-dir)" && pwd -P) || die 16 "cannot resolve the git common dir"
  [ "$GITDIR" != "$common" ] || die 16 "this is the main checkout, not a linked worktree. Land from your worktree (EnterWorktree / claude -w <name>)"
  for op in rebase-merge rebase-apply MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD; do
    [ -e "$GITDIR/$op" ] && die 16 "a git operation ($op) is in progress in this worktree — finish it (resolve, git add, git rebase --continue) or abort it, then rerun subteams-land"
  done
  BRANCH=$(git symbolic-ref -q --short HEAD) || die 16 "HEAD is detached — land works on a branch"
  land_target
  git rev-parse -q --verify "$TREF^{commit}" >/dev/null || die 16 "target branch $TARGET does not exist"
  [ "$BRANCH" != "$TARGET" ] || die 16 "you are on the target branch $TARGET itself — land a worktree branch"
  d=$(_status "$WT") || die 16 "git status failed in $WT"
  [ -z "$d" ] || die 16 "the worktree is not clean (untracked files count) — commit or remove: $(printf '%s\n' "$d" | head -5 | cut -c4- | paste -sd' ' -)"
  land_main_checkout
  [ -n "$MAIN" ] || die 13 "the main repository is bare — no checkout to fast-forward"
  [ "$(git -C "$MAIN" symbolic-ref -q HEAD 2>/dev/null)" = "$TREF" ] \
    || die 13 "the main checkout ($MAIN) is not on $TARGET — nothing moved"
  # fail fast (before the rebase and the suites); the authoritative check repeats under commit-lock
  mgd=$(git -C "$MAIN" rev-parse --absolute-git-dir 2>/dev/null) || die 13 "cannot read the git dir of the main checkout ($MAIN)"
  for op in MERGE_HEAD:merge rebase-merge:rebase rebase-apply:rebase CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert BISECT_LOG:bisect; do
    [ -e "$mgd/${op%%:*}" ] && die 13 "a git ${op#*:} is in progress in the main checkout ($MAIN)$(d=$(git -c core.quotePath=false -C "$MAIN" diff --name-only --diff-filter=U 2>/dev/null | head -10 | paste -sd' ' -); [ -n "$d" ] && printf ' — unmerged: %s' "$d") — nothing moved; finish or abort it there, then rerun"
  done
  d=$(git -c core.quotePath=false -C "$MAIN" diff --cached --name-only 2>/dev/null) || die 13 "git diff --cached failed in the main checkout ($MAIN)"
  [ -z "$d" ] || die 13 "the main checkout ($MAIN) has STAGED changes — nothing moved. Staged: $(printf '%s\n' "$d" | head -10 | paste -sd' ' -). Commit or unstage them (their owner decides), then rerun"
  STATE="$GITDIR/subteams-land.json"
}

_instance_id() { # CLAUDE_SUBTEAMS_INSTANCE_ID, else the coord instance registered on this worktree, else the branch
  local f id=""
  if [ -n "${CLAUDE_SUBTEAMS_INSTANCE_ID:-}" ]; then printf '%s' "$CLAUDE_SUBTEAMS_INSTANCE_ID"; return; fi
  f="$(tc__coord_dir "$WT" 2>/dev/null)/instances.json"
  [ -f "$f" ] && id=$(jq -r --arg w "$WT" '[to_entries[] | select(.value.worktree == $w) | .key] | first // empty' "$f" 2>/dev/null)
  printf '%s' "${id:-$BRANCH}"
}
# _fingerprint <a> <b> -> patch-id of the diff a..b, whitespace preserved; "empty" for no
# diff; rc 1 when it cannot be computed (callers then require fresh agent receipts)
_fingerprint() (
  set -o pipefail
  local out
  out=$(git diff --no-ext-diff --no-color --no-textconv --full-index --binary "$1" "$2" | git patch-id --verbatim) || exit 1
  out="${out%% *}"; printf '%s' "${out:-empty}"
)

# journal: one JSON object, atomic writes (temp file + mv), kept until a successful land
J_ORIG_TIP=""; J_FP=""; J_CP=false; J_FRESH=false; CONFLICTS="[]"; J_PARTIAL="[]"
journal_save() {
  jq -n --arg b "$BRANCH" --arg t "$TARGET" --arg tip "$J_ORIG_TIP" --arg fp "$J_FP" --argjson cp "$J_CP" \
    --argjson fr "$J_FRESH" --argjson c "$CONFLICTS" --argjson pa "$J_PARTIAL" \
    '{branch: $b, target: $t, orig_tip: $tip, orig_fingerprint: $fp, conflict_pending: $cp, fresh_required: $fr, conflicts: $c, partial_ff: $pa}' \
    > "$STATE.tmp.$$" && mv -f "$STATE.tmp.$$" "$STATE" || { rm -f "$STATE.tmp.$$"; die 1 "cannot write the land journal $STATE"; }
}
journal_load() { # sets J_* from the journal when it belongs to this branch and target; else a fresh one
  local j="" mb tip
  tip=$(git rev-parse HEAD)
  [ -f "$STATE" ] && j=$(jq -c --arg b "$BRANCH" --arg t "$TARGET" 'select(.branch == $b and .target == $t)' "$STATE" 2>/dev/null)
  if [ -n "$j" ]; then
    J_CP=$(printf '%s' "$j" | jq '.conflict_pending == true'); J_FRESH=$(printf '%s' "$j" | jq '.fresh_required == true')
    CONFLICTS=$(printf '%s' "$j" | jq -c '.conflicts // [] | if type == "array" then . else [] end')
    J_PARTIAL=$(printf '%s' "$j" | jq -c '.partial_ff // [] | if type == "array" then . else [] end')
  fi
  if [ "$J_CP" = true ]; then              # the user is finishing OUR rebase: keep its baseline
    J_ORIG_TIP=$(printf '%s' "$j" | jq -r '.orig_tip // ""'); J_FP=$(printf '%s' "$j" | jq -r '.orig_fingerprint // ""')
    [ -n "$J_FP" ] || J_FRESH=true
  else                                     # baseline = the branch as it is now, before any rebase
    J_ORIG_TIP="$tip"
    mb=$(git merge-base "$TREF" HEAD 2>/dev/null | head -1)
    if [ -z "$mb" ] || ! J_FP=$(_fingerprint "$mb" HEAD); then J_FP=""; J_FRESH=true; fi
  fi
  journal_save                             # written BEFORE the rebase
}

ONTO=""
land_rebase() { # rebase onto the current target (no locks); sets ONTO; conflict -> exit 10
  local m0 mb f lines files
  m0=$(git rev-parse "$TREF"); ONTO="$m0"
  git merge-base --is-ancestor "$m0" HEAD && return 0
  mb=$(git merge-base "$m0" HEAD | head -1)
  say "rebasing $BRANCH onto $TARGET ($(git rev-parse --short "$m0"))"
  if git rebase -q "$m0" >/dev/null 2>"$LAND_RUN/rebase.err"; then return 0; fi
  if [ ! -d "$GITDIR/rebase-merge" ] && [ ! -d "$GITDIR/rebase-apply" ]; then
    sed 's/^/    /' "$LAND_RUN/rebase.err" >&2; die 1 "git rebase failed without a conflict"
  fi
  files=$(git -c core.quotePath=false diff --name-only --diff-filter=U)
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    lines=$(git -c core.quotePath=false log --format='%h (%an) %s' "$mb..$m0" -- "$f" | head -5 | paste -sd';' - | sed 's/;/; /g' | cut -c1-300)
    CONFLICTS=$(printf '%s' "$CONFLICTS" | jq -c --arg f "$f" --arg by "$lines" '. + [{file: $f, commits: $by}] | unique_by(.file + .commits)')
  done <<< "$files"
  J_CP=true; journal_save
  say "rebase CONFLICT onto $TARGET — land holds no lock while you resolve:"
  printf '%s' "$CONFLICTS" | jq -r '.[] | "    \(.file)  <- \(.commits)"' >&2
  say "resolve the files, git add them, GIT_EDITOR=true git rebase --continue, then run subteams-land again"
  exit 10
}

land_weakening() { # <onto> <tip> -> 14 without a justification; writes $LAND_RUN/msg
  local m0="$1" tip="$2" json rc n just
  json=$(bash "$WEAK" "$m0" "$tip" --json 2>"$LAND_RUN/weak.err"); rc=$?
  case "$rc" in 0|1) ;; *) sed 's/^/    /' "$LAND_RUN/weak.err" >&2; say "the test-weakening detector failed (rc $rc) — refusing (fail-closed)"; return 14 ;; esac
  printf '%s' "$json" | jq -e '(.findings | type) == "array"' >/dev/null 2>&1 || { say "unreadable detector output (no findings array) — refusing"; return 14; }
  n=$(printf '%s' "$json" | jq '.findings | length')
  [ "$rc" -eq 1 ] && [ "$n" -eq 0 ] && { say "the detector exited 1 without findings — refusing"; return 14; }
  just="$JUSTIFY"
  [ -n "$just" ] || just=$(git log --format='%(trailers:key=Test-Change-Justified,valueonly)' "$m0..$tip" | sed '/^[[:space:]]*$/d' | head -3 | paste -sd';' - | _oneline)
  if [ "$n" -gt 0 ] && [ -z "$just" ]; then
    say "test weakening in $TARGET..$BRANCH — refusing without a justification:"
    printf '%s' "$json" | jq -r '.findings[] | "    \(.id)  \(.rule)  \(.path): \(.detail)"' >&2
    say "if intended: rerun with --justify \"<reason>\" (or a 'Test-Change-Justified: <reason>' trailer in the branch)"
    return 14
  fi
  JUSTIFIED_IDS=$(printf '%s' "$json" | jq -r '[.findings[].id] | join(", ")')
  {
    printf "Merge branch '%s' into %s (subteams-land)\n\n" "$BRANCH" "$TARGET"
    printf 'Landed-by: %s\n' "$(_instance_id | _oneline)"
    printf '%s' "$CONFLICTS" | jq -r '.[] | "Land-Conflicts: \(.file) <- \(.commits)"'
    if [ "$n" -gt 0 ]; then
      printf 'Test-Change-Justified: %s\n' "$(printf '%s' "$just" | _oneline)"
      printf '%s' "$json" | jq -r '.findings[] | "Test-Weakening: \(.id) \(.rule) \(.path) \(.detail | gsub("[\n\r\t]"; " ") | .[:200])"'
    fi
  } > "$LAND_RUN/msg"
  [ "$n" -gt 0 ] && JUSTIFY_USED="$just"
  return 0
}

_prune_one() { # <path> <branch> <locked 0|1> <lock reason> — one linked worktree, dry run
  local path="$1" br="$2" locked="$3" reason="$4" why="" pid id ipid tr iwt hb s
  if [ -z "$br" ]; then why="detached HEAD"
  elif [ ! -d "$path" ]; then why="directory missing (git worktree prune)"
  elif ! git merge-base --is-ancestor "refs/heads/$br" "$TREF" 2>/dev/null; then why="not merged into $TARGET"
  elif ! s=$(_status "$path"); then why="git status failed"
  elif [ -n "$s" ]; then why="dirty (uncommitted or untracked files)"
  fi
  if [ -z "$why" ] && [ -n "$PRUNE_INST" ]; then
    while IFS=$'\037' read -r id ipid tr iwt hb; do
      [ -n "$id" ] && [ "$iwt" = "$path" ] || continue
      case "$ipid" in ''|*[!0-9]*) ipid=0 ;; esac
      case "$hb" in ''|*[!0-9]*) hb=0 ;; esac
      if { [ "$ipid" -gt 0 ] && kill -0 "$ipid" 2>/dev/null; } \
         || { [ "$tr" != true ] && [ $(( $(date +%s) - hb )) -lt "${CLAUDE_SUBTEAMS_HEARTBEAT_TTL:-1800}" ]; }; then
        why="live instance $id registered here"; break
      fi
    done <<< "$PRUNE_INST"
  fi
  if [ -z "$why" ] && [ "$locked" -eq 1 ]; then
    pid=$(printf '%s' "$reason" | grep -oE '[0-9]+' | head -1)
    if [ -z "$pid" ]; then why="locked (${reason:-no reason}) — no pid to check"
    elif kill -0 "$pid" 2>/dev/null; then why="locked by live pid $pid"
    fi
  fi
  if [ -n "$why" ]; then printf '  keep       %s (%s): %s\n' "$path" "${br:--}" "$why"
  else printf '  candidate  %s (%s)%s\n' "$path" "$br" "$([ "$locked" -eq 1 ] && echo ' — locked by a dead pid, would be unlocked first')"; fi
}

PRUNE_INST=""
land_prune_dry() { # lists linked worktrees that could be removed; changes nothing
  local top coord line n=0 path="" br="" locked=0 reason=""
  top=$(git rev-parse --show-toplevel 2>/dev/null) || die 16 "not inside a git repository"
  command -v jq >/dev/null 2>&1 || die 16 "jq is required"
  land_target
  git rev-parse -q --verify "$TREF^{commit}" >/dev/null || die 16 "target branch $TARGET does not exist"
  coord="$(tc__coord_dir "$top" 2>/dev/null)/instances.json"
  [ -f "$coord" ] && PRUNE_INST=$(jq -r 'to_entries[] | [.key, (.value.pid // 0 | tostring), (.value.pid_trusted // false | tostring), (.value.worktree // "" | tostring), (.value.heartbeat // 0 | floor | tostring)] | join("\u001f")' "$coord" 2>/dev/null)
  echo "subteams-land --prune --dry-run (target $TARGET) — nothing is removed:"
  while IFS= read -r line || [ -n "$path" ]; do
    case "$line" in
      'worktree '*) path="${line#worktree }"; br=""; locked=0; reason="" ;;
      'branch refs/heads/'*) br="${line#branch refs/heads/}" ;;
      locked|'locked '*) locked=1; reason="${line#locked}"; reason="${reason# }" ;;
      '')
        if [ -n "$path" ]; then
          n=$((n+1)); [ "$n" -gt 1 ] && _prune_one "$path" "$br" "$locked" "$reason"   # entry 1 = main checkout
        fi
        path="" ;;
    esac
  done < <(git worktree list --porcelain 2>/dev/null; echo)
  echo "dry run: nothing removed (removal is not part of 1.51)."
  return 0
}

# ---------------------------------------------------------------------- main

case "${1:-}" in
  __locked|__ff)
    [ -n "${LAND_RUN:-}" ] && [ -d "$LAND_RUN" ] || { echo "[subteams-land] internal subcommand" >&2; exit 64; }
    if [ "$1" = __locked ]; then land_locked_phase; else land_ff; fi
    exit 1 ;;
esac

_justify_ok() { # non-blank and not option-shaped
  case "$1" in -*) return 1 ;; esac
  [ -n "$(printf '%s' "$1" | tr -d '[:space:]')" ]
}
while [ $# -gt 0 ]; do
  case "$1" in
    --into) [ $# -ge 2 ] || { usage; exit 64; }; INTO="$2"; shift 2 ;;
    --into=*) INTO="${1#--into=}"; shift ;;
    --timeout) [ $# -ge 2 ] || { usage; exit 64; }; TIMEOUT="$2"; shift 2 ;;
    --timeout=*) TIMEOUT="${1#--timeout=}"; shift ;;
    --justify) [ $# -ge 2 ] && _justify_ok "$2" || { say "--justify needs a reason (non-blank, not starting with '-')"; exit 64; }; JUSTIFY="$2"; shift 2 ;;
    --justify=*) _justify_ok "${1#--justify=}" || { say "--justify needs a reason (non-blank, not starting with '-')"; exit 64; }; JUSTIFY="${1#--justify=}"; shift ;;
    --prune) PRUNE=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --verify-main) say "--verify-main is not part of 1.51 (cut, plan §11)"; exit 64 ;;
    -h|--help) usage; exit 0 ;;
    *) say "unknown argument: $1"; usage; exit 64 ;;
  esac
done
case "$TIMEOUT" in ''|*[!0-9]*) [ -z "$TIMEOUT" ] || { say "--timeout must be a non-negative integer"; exit 64; } ;; esac

if [ "$PRUNE" -eq 1 ]; then
  [ "$DRY" -eq 1 ] || { say "--prune only exists as --prune --dry-run in 1.51 (removal is manual, see using-git-worktrees)"; exit 64; }
  land_prune_dry; exit $?
fi
[ "$DRY" -eq 0 ] || { say "--dry-run only goes with --prune"; exit 64; }

T_START=$(_ms)
land_preflight
LAND_RUN=$(mktemp -d "${TMPDIR:-/tmp}/subteams-land.XXXXXX") || die 1 "cannot create a temp dir"
trap 'rm -rf "$LAND_RUN"' EXIT
journal_load

finish_fail() { # the journal survives a failed run (baseline, conflicts, fresh verdict)
  J_CP=false; journal_save; exit "$1"
}

attempt=0; wait_gate=0; wait_commit=0; FRESH=0
while :; do
  attempt=$((attempt+1)); JUSTIFY_USED=""; JUSTIFIED_IDS=""
  export LAND_ATTEMPT=$attempt
  _tp attempt-start
  land_rebase
  PIN=$(git rev-parse HEAD)                           # the candidate, pinned
  if [ "$PIN" = "$ONTO" ]; then
    rm -f "$STATE"
    say "nothing to land: $BRANCH has no commits beyond $TARGET (already landed?) — $TARGET not touched"
    exit 0
  fi
  FRESH=0
  [ "$J_FRESH" = true ] && FRESH=1
  if fp=$(_fingerprint "$ONTO" "$PIN"); then [ "$fp" = "$J_FP" ] || FRESH=1; else FRESH=1; fi
  [ "$FRESH" -eq 1 ] && J_FRESH=true
  J_CP=false; journal_save
  land_weakening "$ONTO" "$PIN" || finish_fail $?
  rm -rf "$LAND_RUN/done" "$LAND_RUN/C" "$LAND_RUN/gate.acquired" "$LAND_RUN/commit.acquired" "$LAND_RUN/commit.requested" "$LAND_RUN/ff.claim" "$LAND_RUN/partial"
  export LAND_RUN LAND_WT="$WT" LAND_MAIN="$MAIN" LAND_TREF="$TREF" LAND_M0="$ONTO" LAND_FRESH="$FRESH" LAND_HEAD="$PIN"
  t0=$(_ms)
  _coord gate-lock ${TIMEOUT:+--timeout "$TIMEOUT"} -- bash "$SELF" __locked; rc=$?
  [ -f "$LAND_RUN/gate.acquired" ] && wait_gate=$(( wait_gate + $(cat "$LAND_RUN/gate.acquired") - t0 ))
  [ -f "$LAND_RUN/commit.acquired" ] && wait_commit=$(( wait_commit + $(cat "$LAND_RUN/commit.acquired") - $(cat "$LAND_RUN/commit.requested") ))
  if [ -s "$LAND_RUN/partial" ]; then
    J_PARTIAL=$(jq -R . "$LAND_RUN/partial" | jq -sc --argjson old "$J_PARTIAL" '$old + . | unique')
  fi
  case "$rc" in
    0) break ;;
    20)
      if [ "$attempt" -ge "$MAX_ATTEMPTS" ]; then
        say "target busy: $TARGET moved on each of $attempt attempts (commits outside the locks) — nothing landed. Rerun subteams-land when it is quiet"
        finish_fail 11
      fi
      say "retrying (attempt $((attempt+1)) of $MAX_ATTEMPTS)" ;;
    12|13|15) finish_fail "$rc" ;;
    75) say "lock wait timed out${TIMEOUT:+ (gate-lock --timeout ${TIMEOUT}s)} — another instance holds it"; finish_fail 75 ;;
    *) say "the locked phase failed (rc $rc) — nothing landed"; finish_fail 1 ;;
  esac
done

# rc 0 is not proof: the locked phase must have run (R2: coord.sh with the flag off
# exits 0 without running anything) and C must be in the target's history (C itself or
# a later commit: bots commit outside the locks).
C=$(cat "$LAND_RUN/C" 2>/dev/null)
if [ ! -f "$LAND_RUN/done" ] || [ -z "$C" ]; then
  say "the gate did not run (coord.sh returned 0 without executing the locked phase) — nothing verified; refusing"; finish_fail 12
fi
T=$(git rev-parse "$C^{tree}")
_tp after-ff
if ! git merge-base --is-ancestor "$C" "$TREF" 2>/dev/null; then
  say "INTERNAL: $TARGET does not contain the merge commit $C — inspect it NOW"; exit 1
fi
git merge --ff-only -q "$C" >/dev/null 2>&1 || say "WARNING: could not fast-forward $BRANCH to $C (do it by hand: git merge --ff-only $C)"
rm -f "$STATE"
T_END=$(_ms)
{
  echo "subteams-land: landed $BRANCH into $TARGET"
  echo "  merge commit:  $C"
  echo "  tested tree:   $T"
  echo "  attempts:      $attempt"
  echo "  lock wait:     gate-lock $((wait_gate / 1000)).$(printf '%03d' $((wait_gate % 1000)))s, commit-lock ${wait_commit}ms"
  echo "  wall time:     $(( (T_END - T_START) / 1000 )).$(printf '%03d' $(( (T_END - T_START) % 1000 )))s"
  if [ -s "$LAND_RUN/suites" ]; then echo "  suites:        $(awk -F'\t' '{printf "%s%s (%s)", (NR>1?", ":""), $1, ($2=="receipt"?"green receipt for this tree":"ran green")}' "$LAND_RUN/suites")"
  else echo "  suites:        none (no contract, nothing discovered)"; fi
  if [ "$CONFLICTS" != "[]" ]; then printf '%s' "$CONFLICTS" | jq -r '.[] | "  conflict:      \(.file) <- \(.commits)"'
  else echo "  conflicts:     none"; fi
  if [ -n "$JUSTIFY_USED" ]; then echo "  justification: $JUSTIFY_USED (findings: $JUSTIFIED_IDS)"
  else echo "  justification: none needed"; fi
  [ "$FRESH" -eq 1 ] && echo "  agent check:   content changed in the rebase — agent receipts verified against $TARGET's contract"
}
exit 0
