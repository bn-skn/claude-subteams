#!/usr/bin/env bash
# check-test-weakening.sh — finds changes that weaken the tests between two revisions
# (IMPL-PLAN 1.51.0 R9 / §11). Used by subteams-land (refuses with exit 14 unless the
# change is justified) and by reviewers (skills/code-review checklist).
#
#   check-test-weakening.sh <base> <tip> [--json]      (run inside the repository)
#   check-test-weakening.sh --config-at <rev>          effective test config AT <rev>:
#       its contract, or discovery resolved on that revision's files (JSON like
#       `subteams-tests config`). Used by subteams-land for a target without a contract.
#
# Range: merge-base(<base>, <tip>)..<tip> — what the branch itself changed. Rules:
#   test-deleted     a test file deleted, or renamed to a name no runner picks up
#                    (tests/a.test.js -> tests/a.test.js.off);
#   skip-marker      added line, in a TEST FILE or a RUNNER CONFIG (package.json,
#                    pytest.ini, setup.cfg, tox.ini, pyproject.toml, conftest.py,
#                    vitest/jest/vite/playwright/cypress/karma configs, .mocharc, CI yml,
#                    Makefile): .skip( .only( xit( xdescribe( fit( fdescribe( it.todo
#                    @pytest.mark.skip @pytest.mark.xfail @unittest.skip t.Skip(
#                    -k 'not --deselect; in a runner config also exclusion keys
#                    (testPathIgnorePatterns, modulePathIgnorePatterns, --ignore /
#                    --ignore-glob; `exclude:` in vitest/jest/vite configs);
#   suppression      added line in a test file or runner config: eslint-disable
#                    @ts-ignore @ts-expect-error # noqa # type: ignore;
#   or-true          added `|| true` / `|| :` on a line that runs a test runner, lint or
#                    tsc (any non-prose file);
#   assert-decrease  fewer expect( / assert occurrences across the changed test files
#                    (moving an assertion between them is not a decrease);
#   contract-change  the test contract block (CLAUDE.md / AGENTS.md, subteams:test-suites
#                    v1) differs from the base or was removed / declined / broken; with no
#                    contract at the base: a contract added (or `none` declared) that
#                    does not keep every suite discovery runs automatically there;
#   runner-change    the runner behind a base auto suite changed: package.json
#                    scripts.<name> its command calls (npm/pnpm/yarn/bun), or a
#                    vitest/jest/vite config.
# Line rules skip docs-class files (prose). Test files = the built-in test globs,
# `test*.sh`-style shell suites, plus the base contract's test_globs.
# In the claude-subteams repository itself (scripts/check-test-weakening.sh and a
# plugin.json named claude-subteams at <tip>) this script and its fixtures
# (tests/fixtures/land/) are excluded: they contain every pattern.
# Finding ids are stable: <rule>:<sha1 of rule, path, line text>[:10] — no line numbers
# or commit ids, so a rebase keeps them.
# Exit: 0 clean · 1 findings · 2 usage / git error.
set -u
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR CDPATH

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || exit 2
# shellcheck source=scripts/lib-testclass.sh
. "$SCRIPT_DIR/lib-testclass.sh" || { echo "[check-test-weakening] cannot load lib-testclass.sh" >&2; exit 2; }

die() { echo "[check-test-weakening] $*" >&2; exit 2; }
JSON=0; CFG_AT=""; args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --json) JSON=1; shift ;;
    --config-at) [ $# -ge 2 ] || die "--config-at needs a revision"; CFG_AT="$2"; shift 2 ;;
    -h|--help) sed -n '2,45p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) args+=("$1"); shift ;;
  esac
done
command -v jq >/dev/null 2>&1 || die "jq is required"
REPO=$(git rev-parse --show-toplevel 2>/dev/null) || die "not inside a git repository"
WORK=$(mktemp -d "${TMPDIR:-/tmp}/ctw.XXXXXX") || die "cannot create a temp dir"
trap 'rm -rf "$WORK"' EXIT

# ----------------------------------------------------------- config at a revision
DISC_RE='(^|/)(package\.json|pnpm-workspace\.yaml|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?|package-lock\.json|npm-shrinkwrap\.json|(playwright|cypress)\.config\.[^/]*)$|^(pyproject\.toml|pytest\.ini|setup\.py|setup\.cfg|conftest\.py|uv\.lock|poetry\.lock|go\.mod|Cargo\.toml|Makefile|makefile|GNUmakefile)$'
config_at() { # <rev> -> {state, contract_sha, config} on stdout; rc 2 on error
  local rev="$1" rc d rec mode type sha path tree c
  tc_contract_load "$REPO" "rev:$rev" >/dev/null 2>&1; rc=$?
  case "$rc" in
    0) jq -nc --arg s "$TC_CONTRACT_SHA" --argjson c "$TC_CONTRACT_JSON" '{state: "v1", contract_sha: $s, config: $c}'; return 0 ;;
    1|4) ;;
    *) echo "[check-test-weakening] contract at $rev unreadable: ${TC_ERR:-error}" >&2; return 2 ;;
  esac
  # discovery on a snapshot of the revision's discovery inputs only (no checkout)
  d="$WORK/snap.$RANDOM"; mkdir -p "$d" || return 2
  git -C "$REPO" ls-tree -r -z --full-tree "$rev" > "$WORK/ls" 2>/dev/null || return 2
  while IFS= read -r -d '' rec; do
    mode="${rec%% *}"; rec="${rec#* }"; type="${rec%% *}"; rec="${rec#* }"; sha="${rec%%$'\t'*}"; path="${rec#*$'\t'}"
    [ "$type" = blob ] && { [ "$mode" = 100644 ] || [ "$mode" = 100755 ]; } || continue
    [[ $path =~ $DISC_RE ]] || continue
    mkdir -p "$d/$(dirname "$path")" && git -C "$REPO" cat-file blob "$sha" > "$d/$path" || return 2
  done < "$WORK/ls"
  [ "$(git -C "$REPO" cat-file -t "$rev:tests" 2>/dev/null)" = tree ] && { mkdir -p "$d/tests"; : > "$d/tests/.keep"; }
  git -C "$d" init -q 2>/dev/null && git -C "$d" add -A 2>/dev/null || return 2
  tree=$(git -C "$d" write-tree) || return 2
  c=$(git -C "$d" -c user.name=subteams -c user.email=subteams@localhost commit-tree "$tree" -m snapshot) || return 2
  git -C "$d" update-ref refs/heads/snap "$c" && git -C "$d" symbolic-ref HEAD refs/heads/snap || return 2
  bash "$SCRIPT_DIR/discover-tests.sh" --root "$d" config 2>/dev/null || return 2
  rm -rf "$d"
}
if [ -n "$CFG_AT" ]; then
  [ "${#args[@]}" -eq 0 ] || die "usage: check-test-weakening.sh --config-at <rev>"
  r=$(git rev-parse -q --verify "$CFG_AT^{commit}") || die "unknown revision: $CFG_AT"
  config_at "$r"; exit $?
fi

[ "${#args[@]}" -eq 2 ] || die "usage: check-test-weakening.sh <base> <tip> [--json]"
BASE=$(git rev-parse -q --verify "${args[0]}^{commit}") || die "unknown revision: ${args[0]}"
TIP=$(git rev-parse -q --verify "${args[1]}^{commit}") || die "unknown revision: ${args[1]}"
MB=$(git merge-base "$BASE" "$TIP" 2>/dev/null | head -1); [ -n "$MB" ] || MB="$BASE"

# self-exclusion only inside the claude-subteams repository
EXCLUDE_RE=''
if git cat-file -e "$TIP:scripts/check-test-weakening.sh" 2>/dev/null \
   && [ "$(git cat-file -p "$TIP:.claude-plugin/plugin.json" 2>/dev/null | jq -r '.name // empty' 2>/dev/null)" = claude-subteams ]; then
  EXCLUDE_RE='^(scripts/check-test-weakening\.sh|tests/fixtures/land/.*)$'
fi
excluded() { [ -n "$EXCLUDE_RE" ] && [[ $1 =~ $EXCLUDE_RE ]]; }

SKIP_RE='\.(skip|only)\(|(^|[^A-Za-z0-9_.])(xit|xdescribe|fit|fdescribe)\(|(^|[^A-Za-z0-9_])it\.todo|@pytest\.mark\.(skip|xfail)|@unittest\.skip|(^|[^A-Za-z0-9_])t\.Skip\(|-k[[:space:]=]*["'"'"']?not[[:space:]]|--deselect'
EXCL_RE='testPathIgnorePatterns|modulePathIgnorePatterns|--ignore(-glob)?([=[:space:]]|$)'
EXCL_JS_RE='(^|[^A-Za-z0-9_])exclude["'"'"']?[[:space:]]*:'
SUPP_RE='eslint-disable|@ts-ignore|@ts-expect-error|#[[:space:]]*noqa|#[[:space:]]*type:[[:space:]]*ignore'
ORTRUE_RE='\|\|[[:space:]]*(true|:)([[:space:];)&|]|$)'
TESTCMD_RE='(^|[^A-Za-z0-9_-])(vitest|jest|mocha|pytest|unittest|tox|phpunit|rspec|eslint|tsc|subteams-tests|(npm|pnpm|yarn|bun)( run)? (test|lint)|go test|cargo test|make (test|check|lint))([^A-Za-z0-9_-]|$)|(^|[[:space:];&|(])(bash|sh|python3?|node|\./)[[:space:]]*[^[:space:]]*test[^/[:space:]]*\.(sh|py|js|ts)'
RUNNER_CFG_RE='(^|/)(package\.json|pytest\.ini|setup\.cfg|tox\.ini|pyproject\.toml|conftest\.py|[Mm]akefile|GNUmakefile|\.mocharc[^/]*|(vitest|jest|vite|playwright|cypress|karma)\.config\.[^/]*|vitest\.workspace\.[^/]*)$|^\.github/workflows/[^/]*\.ya?ml$|(^|/)\.gitlab-ci\.ya?ml$|^\.circleci/'
TEST_NAME_RE='(^|/)[^/]*\.(test|spec)\.[cm]?[jt]sx?$|(^|/)test_[^/]*\.py$|(^|/)[^/]*_test\.(py|go|rb)$|(^|/)[^/]*_spec\.rb$|(^|/)test[^/]*\.(sh|bash)$|(^|/)[^/]*[-_]test\.(sh|bash)$'
ASSERT_RE='expect\(|assert'
JSCFG_RE='(^|/)(vitest|jest|vite)\.config\.[^/]+$|(^|/)vitest\.workspace\.[^/]+$'

# base effective config (contract, or discovery at the merge-base)
BCFG=$(config_at "$MB") || die "cannot resolve the test config at the merge-base"
B_STATE=$(printf '%s' "$BCFG" | jq -r '.state // "none"'); B_JSON=$(printf '%s' "$BCFG" | jq -c '.config')
B_SHA=$(printf '%s' "$BCFG" | jq -r '.contract_sha // "none"')
tc_contract_load "$REPO" "rev:$MB" >/dev/null 2>&1; B_CRC=$?; B_FILE="$TC_CONTRACT_FILE"; B_CST="$TC_CONTRACT_STATE"

TG=$(printf '%s' "$TC_DEFAULT_TEST_GLOBS" | jq -c '. + ["**/test*.sh","**/test*.bash","**/*_test.sh","**/*-test.sh"]')
[ "$B_STATE" = v1 ] && TG=$(printf '%s' "$TG" | jq -c --argjson c "$B_JSON" '. + ($c.test_globs // [])')
_g=(); while IFS= read -r g; do _g+=("$g"); done < <(printf '%s' "$TG" | jq -r '.[]')
tc_globs_re "${_g[@]}"; TEST_RE="$TC_RE"
is_test() { tc_re_match "$1" "$TEST_RE"; }

FIND=""
add() { # <rule> <path> <text for the id> <detail>
  local id
  id="$1:$(printf '%s\0%s\0%s' "$1" "$2" "$3" | tc_sha1 | cut -c1-10)"
  case "$FIND" in *"\"id\":\"$id\""*) return 0 ;; esac
  FIND="$FIND$(jq -nc --arg id "$id" --arg r "$1" --arg p "$2" --arg d "$4" '{id: $id, rule: $r, path: $p, detail: $d}')"$'\n'
}

# name-status, NUL-delimited: "<status>\0<path>[\0<new path>]" -> "<status>\t<a>\t<b>" lines
git -c core.quotePath=false diff --name-status -z -M "$MB" "$TIP" > "$WORK/ns" 2>/dev/null || die "git diff --name-status failed"
NS="$WORK/ns.tsv"
{ while IFS= read -r -d '' st; do
    IFS= read -r -d '' a || break
    b="$a"; case "$st" in R*|C*) IFS= read -r -d '' b || break ;; esac
    printf '%s\t%s\t%s\n' "$st" "$a" "$b"
  done < "$WORK/ns"; } > "$NS"

# 1. deleted test files; renamed out of the test set
while IFS=$'\t' read -r st a b; do
  excluded "$a" && continue
  case "$st" in
    D) is_test "$a" && add test-deleted "$a" "" "test file deleted" ;;
    R*) if is_test "$a" && [[ $a =~ $TEST_NAME_RE ]] && ! [[ $b =~ $TEST_NAME_RE ]]; then
          add test-deleted "$a" "$b" "test file renamed out of the test set: $a -> $b"
        fi ;;
  esac
done < "$NS"

# 2. added lines
git -c core.quotePath=false diff -U0 --no-color --no-ext-diff --no-textconv -M "$MB" "$TIP" > "$WORK/diff" 2>/dev/null || die "git diff failed"
awk '
  /^diff --git / { hdr = 1; f = ""; next }
  hdr && /^\+\+\+ / { f = substr($0, 5); sub(/^b\//, "", f); if (f == "/dev/null") f = ""; next }
  /^@@/ { hdr = 0; next }
  !hdr && f != "" && /^\+/ { l = substr($0, 2); gsub(/\t/, " ", l); print f "\t" l }' "$WORK/diff" > "$WORK/added" || die "diff parse failed"
while IFS=$'\t' read -r p l; do
  [ -n "$p" ] || continue
  excluded "$p" && continue
  tc_is_docs_class "$p" && continue
  scope=0; cfg=0
  [[ $p =~ $RUNNER_CFG_RE ]] && { scope=1; cfg=1; }
  is_test "$p" && scope=1
  if [ "$scope" -eq 1 ]; then
    [[ $l =~ $SKIP_RE ]] && add skip-marker "$p" "$l" "skips or focuses tests: ${l:0:160}"
    if [ "$cfg" -eq 1 ] && { [[ $l =~ $EXCL_RE ]] || { [[ $p =~ $JSCFG_RE ]] && [[ $l =~ $EXCL_JS_RE ]]; }; }; then
      add skip-marker "$p" "$l" "excludes tests in a runner config: ${l:0:160}"
    fi
    [[ $l =~ $SUPP_RE ]] && add suppression "$p" "$l" "suppresses a check: ${l:0:160}"
  fi
  [[ $l =~ $ORTRUE_RE ]] && [[ $l =~ $TESTCMD_RE ]] && add or-true "$p" "$l" "failure of a test/lint command ignored: ${l:0:160}"
done < "$WORK/added"

# 3. assertion count across the changed test files (A/M/R; deletions are rule 1)
old=0; new=0; dec=""
while IFS=$'\t' read -r st a b; do
  case "$st" in A|M|R*) ;; *) continue ;; esac
  is_test "$b" || is_test "$a" || continue
  excluded "$b" && continue
  o=0
  if [ "$st" != A ]; then o=$(git show "$MB:$a" 2>/dev/null | grep -oE "$ASSERT_RE" | wc -l); fi
  n=$(git show "$TIP:$b" 2>/dev/null | grep -oE "$ASSERT_RE" | wc -l)
  old=$((old + o)); new=$((new + n))
  [ "$n" -lt "$o" ] && dec="$dec${dec:+, }$b ($o -> $n)"
done < "$NS"
[ "$new" -lt "$old" ] && add assert-decrease "${dec%% *}" "$dec" "assertions in changed test files: $old -> $new ($dec)"

# 4. the test contract block
tc_contract_load "$REPO" "rev:$TIP" >/dev/null 2>&1; T_CRC=$?
T_CST="$TC_CONTRACT_STATE"; T_JSON="$TC_CONTRACT_JSON"; T_SHA="$TC_CONTRACT_SHA"; T_FILE="$TC_CONTRACT_FILE"
if [ "$B_CRC" -eq 0 ]; then
  if [ "$T_CRC" -eq 0 ]; then
    if [ "$B_SHA" != "$T_SHA" ]; then
      d=$(jq -nr --argjson a "$B_JSON" --argjson b "$T_JSON" '
        ($a.suites | map({key: .name, value: .}) | from_entries) as $A
        | ($b.suites | map({key: .name, value: .}) | from_entries) as $B
        | [ ($A | keys[] | select($B[.] == null) | "suite \(.) removed"),
            ($B | keys[] | select($A[.] == null) | "suite \(.) added (\($B[.].run))"),
            ($A | keys[] | select($B[.] != null) as $k
              | (if $A[$k].run != $B[$k].run then "\($k): \($A[$k].run) -> \($B[$k].run)" else empty end),
                (if $A[$k].cmd != $B[$k].cmd then "\($k): cmd changed" else empty end),
                (if $A[$k].cwd != $B[$k].cwd then "\($k): cwd changed" else empty end),
                (if $A[$k].paths != $B[$k].paths then "\($k): paths changed" else empty end),
                (if $A[$k].kind != $B[$k].kind then "\($k): kind changed" else empty end)),
            (if $a.small_change != $b.small_change then "small_change \($a.small_change.max_lines)/\($a.small_change.max_files) -> \($b.small_change.max_lines)/\($b.small_change.max_files)" else empty end),
            (if [$a.ui_globs, $a.ui_exclude, $a.code_globs, $a.test_globs] != [$b.ui_globs, $b.ui_exclude, $b.code_globs, $b.test_globs] then "globs changed" else empty end)
          ] | if length == 0 then "contract text changed" else join("; ") end') || die "contract comparison failed"
      add contract-change "${T_FILE:-$B_FILE}" "$B_SHA>$T_SHA" "test contract changed: $d"
    fi
  else
    add contract-change "$B_FILE" "$B_SHA>$T_CST" "test contract $([ "$T_CST" = none ] && echo 'declined (none marker)' || { [ "$T_CST" = absent ] && echo removed || echo 'broken'; })"
  fi
elif [ "$B_CST" = absent ] && [ "$T_CRC" -ne 1 ]; then
  # no contract at the base: suites discovery ran automatically must survive
  if [ "$T_CRC" -eq 0 ]; then
    miss=$(jq -nr --argjson a "$B_JSON" --argjson b "$T_JSON" '
      [$a.suites[] | select(.run == "auto") | . as $s
       | select(any($b.suites[]; .run == "auto" and .cmd == $s.cmd and .cwd == $s.cwd) | not) | "\(.name) (\(.cmd))"] | join(", ")') || die "contract comparison failed"
    [ -n "$miss" ] && add contract-change "$T_FILE" "absent>$T_SHA" "test contract added without the suite(s) discovery ran automatically: $miss"
  elif [ "$T_CST" = none ]; then
    n=$(printf '%s' "$B_JSON" | jq '[.suites[] | select(.run == "auto")] | length')
    [ "$n" -gt 0 ] && add contract-change "$T_FILE" "absent>none" "test contract declined (none marker) where discovery ran $n suite(s) automatically"
  else
    add contract-change "$T_FILE" "absent>broken" "test contract added broken"
  fi
fi

# 5. runner definitions behind the base's auto suites
while IFS=$'\037' read -r name cmd cwd; do
  [ -n "$cmd" ] || continue
  if [[ $cmd =~ ^(npm|pnpm|yarn|bun)[[:space:]]+((run|run-script)[[:space:]]+)?([A-Za-z0-9:_.@/-]+) ]]; then
    s="${BASH_REMATCH[4]}"; [ "$s" = t ] && s=test
    pk="package.json"; [ "$cwd" = . ] || pk="$cwd/package.json"
    excluded "$pk" && continue
    ov=$(git show "$MB:$pk" 2>/dev/null | jq -c --arg s "$s" '.scripts[$s] // null' 2>/dev/null)
    nv=$(git show "$TIP:$pk" 2>/dev/null | jq -c --arg s "$s" '.scripts[$s] // null' 2>/dev/null)
    [ "$ov" != "$nv" ] && add runner-change "$pk" "$name>$s>$nv" "suite $name runs scripts.$s, changed: ${ov:-null} -> ${nv:-null}"
  fi
  # a script file the suite command runs (bash|sh|python|python3 <file>, ./<file>)
  f=""
  if [[ $cmd =~ ^(bash|sh|python|python3)[[:space:]]+([^[:space:]-][^[:space:];&|]*) ]]; then f="${BASH_REMATCH[2]}"
  elif [[ $cmd =~ ^\./([^[:space:];&|]+) ]]; then f="${BASH_REMATCH[1]}"; fi
  if [ -n "$f" ] && [ "${f#/}" = "$f" ]; then
    [ "$cwd" = . ] || f="$cwd/$f"
    f=$(printf '%s' "$f" | sed -e 's#/\./#/#g' -e 's#^\./##')
    if ! excluded "$f" && ! git -C "$REPO" diff --quiet "$MB" "$TIP" -- ":(literal)$f" 2>/dev/null; then
      add runner-change "$f" "$name>$f" "suite $name runs $f, which this branch changed"
    fi
  fi
done < <(printf '%s' "$B_JSON" | jq -r '.suites[]? | select(.run == "auto") | [(.name // ""), (.cmd // ""), (.cwd // ".")] | join("\u001f")')
if [ "$(printf '%s' "$B_JSON" | jq '[.suites[]? | select(.run == "auto")] | length')" -gt 0 ]; then
  while IFS=$'\t' read -r st a b; do
    for p in "$a" "$b"; do
      excluded "$p" && continue
      [[ $p =~ $JSCFG_RE ]] || continue
      # vite.config is a build config when the package has its own vitest config
      if [[ ${p##*/} =~ ^vite\.config\. ]] \
         && { git -C "$REPO" ls-tree --name-only "$TIP" -- "$(dirname "$p")/" 2>/dev/null; git -C "$REPO" ls-tree --name-only "$MB" -- "$(dirname "$p")/" 2>/dev/null; } \
            | grep -qE '(^|/)vitest\.config\.[^/]+$'; then continue; fi
      add runner-change "$p" "$st" "test runner config changed ($st)"; break
    done
  done < "$NS"
fi

N=$(printf '%s' "$FIND" | sed '/^$/d' | wc -l)
if [ "$JSON" -eq 1 ]; then
  printf '%s' "$FIND" | jq -sc --arg base "$BASE" --arg tip "$TIP" --arg mb "$MB" '{base: $base, tip: $tip, merge_base: $mb, findings: .}' || die "cannot build JSON"
else
  if [ "$N" -eq 0 ]; then echo "no test weakening in ${MB:0:12}..${TIP:0:12}"
  else printf '%s' "$FIND" | jq -r '"\(.id)  \(.rule)  \(.path): \(.detail)"'; fi
fi
[ "$N" -eq 0 ]
