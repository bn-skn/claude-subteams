#!/usr/bin/env bash
# test-land.sh — DoD harness for subteams-land (scripts/land.sh) and the test-weakening
# detector (scripts/check-test-weakening.sh). IMPL-PLAN 1.51.0 §7 as amended by §10/§11.
# Isolated like test-hooks.sh: temp git repos, XDG_CACHE_HOME (receipts) and
# CLAUDE_SUBTEAMS_COORD_HOME (registry, locks) under $TMPDIR; the live stores are never
# touched. Fake live instances = `coord.sh register --pid <background sleep>`.
# Deterministic races go through LAND_TEST_HOOK (land.sh runs it at named points when
# LAND_TEST_MODE=1); L1 also runs three lands truly concurrently.
#
#   bash scripts/test-land.sh              all sections (exit 0 = all PASS)
#   TL_ONLY='^L1$' bash scripts/test-land.sh   only sections matching the regex
#   LAND_SH=<land.sh copy> bash scripts/test-land.sh   run against another land.sh
#   bash scripts/test-land.sh --mutate     negative control: every mutant M1-M4 of
#                                          land.sh must make its KEY check FAIL
set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SELF="$DIR/scripts/test-land.sh"
LAND="${LAND_SH:-$DIR/scripts/land.sh}"
COORD="$DIR/scripts/coord.sh"
TESTS="$DIR/scripts/discover-tests.sh"
WEAK="$DIR/scripts/check-test-weakening.sh"
LIB="$DIR/scripts/lib-testclass.sh"
FIX="$DIR/tests/fixtures/land"
command -v jq >/dev/null || { echo "jq required"; exit 2; }
command -v flock >/dev/null || { echo "flock required"; exit 2; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-land-XXXXXX") || exit 2
PIDS=""
cleanup() { local p; for p in $PIDS; do kill "$p" 2>/dev/null; done; rm -rf "$TMP"; }
trap cleanup EXIT
cd "$TMP" || exit 2

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY CLAUDE_SUBTEAMS_LAND_TARGET \
      CLAUDE_SUBTEAMS_INSTANCE_ID LAND_TEST_HOOK CLAUDE_SUBTEAMS_SKIP_TEST_GATE CLAUDE_SUBTEAMS_AUTONOMY
mkdir -p "$TMP/home"
export HOME="$TMP/home" XDG_CACHE_HOME="$TMP/cache" CLAUDE_SUBTEAMS_COORD_HOME="$TMP/coord"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export CLAUDE_PLUGIN_ROOT="$DIR" CLAUDE_SUBTEAMS_MULTI_INSTANCE=1 LAND_TEST_MODE=1

FAILS=0; PASSES=0
check() { # <name> <expected> <actual>
  if [ "$2" = "$3" ]; then echo "PASS $1"; PASSES=$((PASSES+1)); else echo "FAIL $1: expected [$2] got [$3]"; FAILS=$((FAILS+1)); fi
}
sec() { [ -z "${TL_ONLY:-}" ] || [[ $1 =~ $TL_ONLY ]]; }
has() { case "$2" in *"$1"*) echo 1 ;; *) echo 0 ;; esac; }

# ------------------------------------------------------------------ mutation mode
if [ "${1:-}" = --mutate ]; then
  # <id>|<sed program on land.sh>|<TL_ONLY>|<the KEY check that must FAIL>
  MUTANTS='M1|/# mut:M1$/d|^rewind$|KEY rewind: target rewound while waiting for commit-lock -> retry (attempts 2)
M2|/# mut:M2$/s/rc=\$?/rc=0/|^L3$|KEY L3 semantic conflict: Y -> 12
M3|/# mut:M3$/s/merge --ff-only --no-overwrite-ignore --no-autostash --no-squash -q/reset -q --hard/|^L4$|KEY L4 dirty overlapping file -> 13
M4|/# mut:M4$/s/rev:\$m0/rev:HEAD/|^L10b$|KEY L10b justified opt-in flip still runs the target suite -> 12'
  mfail=0
  while IFS='|' read -r id prog only key; do
    [ -n "$id" ] || continue
    m="$TMP/mut-$id"; mkdir -p "$m"; cp -R "$DIR/scripts" "$m/scripts"
    sed "$prog" "$DIR/scripts/land.sh" > "$m/scripts/land.sh"
    if cmp -s "$DIR/scripts/land.sh" "$m/scripts/land.sh"; then echo "FAIL mutant $id: sed changed nothing"; mfail=$((mfail+1)); continue; fi
    if ! bash -n "$m/scripts/land.sh"; then echo "FAIL mutant $id: does not parse (would prove nothing)"; mfail=$((mfail+1)); continue; fi
    out=$(LAND_SH="$m/scripts/land.sh" TL_ONLY="$only" bash "$SELF" 2>&1); rc=$?
    if [ "$rc" -ne 0 ] && printf '%s\n' "$out" | grep -qF "FAIL $key"; then echo "PASS mutant $id caught: FAIL $key"
    else echo "FAIL mutant $id NOT caught (rc $rc)"; printf '%s\n' "$out" | grep -E '^(PASS|FAIL)' | sed 's/^/    /'; mfail=$((mfail+1)); fi
  done <<< "$MUTANTS"
  echo "mutants not caught: $mfail"
  [ "$mfail" -eq 0 ]; exit $?
fi

# ------------------------------------------------------------------ fixture repo
CONTRACT='{"suites":[{"name":"unit","cmd":"bash test.sh","paths":["*.sh","shared.txt"]}],"code_globs":["*.sh"]}'
ctr() { printf '# P\n\n<!-- subteams:test-suites v1 -->\n```json\n%s\n```\n<!-- /subteams:test-suites -->\n' "$2" > "$1"; }
mkfix() { # <name> [contract json | none] -> repo path (branch main, one commit)
  local r="$TMP/$1"
  mkdir -p "$r/tests" && git -C "$r" init -q -b main
  printf 'greet() { echo "hello $1"; }\n' > "$r/lib.sh"
  printf 'greet world >/dev/null\n' > "$r/app.sh"
  printf 'color=red\nsize=10\n' > "$r/shared.txt"
  printf '# notes\n' > "$r/notes.md"
  cat > "$r/test.sh" <<'EOF'
#!/usr/bin/env bash
# fixture suite: shared.txt holds key=value lines; every *.sh sources cleanly (its calls resolve)
fail=0
while IFS= read -r l; do
  [ -z "$l" ] && continue
  printf '%s\n' "$l" | grep -qE '^[a-z0-9_]+=[^=]+$' || { echo "bad line in shared.txt: $l"; fail=1; }
done < shared.txt
( set -e; . ./lib.sh; for f in *.sh; do case "$f" in lib.sh|test.sh) continue ;; esac; . "./$f"; done ) >/dev/null 2>&1 \
  || { echo "a call does not resolve"; fail=1; }
exit $fail
EOF
  printf "it('extra', () => { expect(1).toBe(1) })\n" > "$r/tests/extra.test.js"
  printf '.claude/worktrees/\n' > "$r/.gitignore"
  [ "${2:-}" = none ] || ctr "$r/CLAUDE.md" "${2:-$CONTRACT}"
  git -C "$r" add -A && git -C "$r" commit -q -m base
  echo "$r"
}
mkwt() { git -C "$1" worktree add -q -b "$3" "$2" main >/dev/null 2>&1; echo "$2"; }   # <repo> <path> <branch>
cm() { git -C "$1" add -A && GIT_AUTHOR_NAME="${3:-t}" git -C "$1" commit -q -m "$2"; }  # <wt> <msg> [author]
setl() { sed -i "s/^$2=.*/$2=$3/" "$1/shared.txt"; }                                       # <wt> <key> <value>
reg() { # <id> <worktree> — a fake live instance (trusted pid of a background sleep)
  sleep 900 & local p=$!; PIDS="$PIDS $p"
  (cd "$2" && bash "$COORD" register --id "$1" --pid "$p" --worktree "$2" --branch "$1") >/dev/null 2>&1
}
RC=0; OUT=""; ERR=""
land() { # <wt> [args] -> RC OUT ERR
  local wt="$1"; shift
  (cd "$wt" || exit 99; bash "$LAND" "$@") >"$TMP/l.out" 2>"$TMP/l.err"
  RC=$?; OUT=$(cat "$TMP/l.out"); ERR=$(cat "$TMP/l.err")
}
resolve() { # <wt> — keep both sides of every conflicted file, continue the rebase
  local f
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    grep -vE '^(<<<<<<<|=======|>>>>>>>)' "$1/$f" > "$1/$f.tmp" && mv "$1/$f.tmp" "$1/$f"
    git -C "$1" add -- "$f"
  done < <(git -C "$1" diff --name-only --diff-filter=U)
  (cd "$1" && GIT_EDITOR=true git rebase --continue) >/dev/null 2>&1
}
trailer() { git -C "$1" log -1 --format="%(trailers:key=$3,valueonly)" "$2" | sed '/^$/d'; }   # <repo> <rev> <key>
red_receipts() { cat "$XDG_CACHE_HOME"/claude-subteams/receipts/*/*-suite-*.json 2>/dev/null | jq -s --arg t "$1" '[.[] | select(.exit != 0 and .tree == $t)] | length'; }
snap_tree() { (. "$LIB"; tc_snapshot_tree "$1"); }
mk_hook() { # <file> <once|always> — at before-commit-lock: a bot commits to main outside the locks
  cat > "$1" <<EOF
#!/usr/bin/env bash
[ "\$1" = before-commit-lock ] || exit 0
$([ "$2" = once ] && printf '[ -e "%s.done" ] && exit 0; : > "%s.done"' "$1" "$1")
echo "bot \$(date +%s%N)" >> "\$HOOK_MAIN/notes.md"
git -C "\$HOOK_MAIN" commit -q -am "bot: notes" && echo bot >> "$1.count"
EOF
}

# ======================================================================= L1
if sec L1; then
echo "--- L1: three instances change the same line of shared.txt, three concurrent lands"
R=$(mkfix l1)
WA=$(mkwt "$R" "$TMP/l1-wa" wa); WB=$(mkwt "$R" "$TMP/l1-wb" wb); WC=$(mkwt "$R" "$R/.claude/worktrees/wc" wc)
reg A "$WA"; reg B "$WB"; reg C "$WC"
setl "$WA" color amber; cm "$WA" "A: amber" A
setl "$WB" color blue;  cm "$WB" "B: blue" B
setl "$WC" color cyan;  cm "$WC" "C: cyan" C
land_loop() { # <wt> <id> — land, resolve on 10, up to 6 runs; writes $TMP/l1-<id>.res "<first rc> <last rc> <runs>"
  local first="" rc=0 n=0 t0 t1
  while [ "$n" -lt 6 ]; do
    n=$((n+1)); t0=$(date +%s%3N)
    (cd "$1" || exit 99; CLAUDE_SUBTEAMS_INSTANCE_ID="$2" bash "$LAND") >"$TMP/l1-$2.$n.out" 2>"$TMP/l1-$2.$n.err"; rc=$?
    t1=$(date +%s%3N); echo "$2 run $n rc $rc $((t1 - t0)) ms" >> "$TMP/l1-times"
    [ -n "$first" ] || first=$rc
    [ "$rc" -eq 10 ] && { resolve "$1"; continue; }
    break
  done
  echo "$first $rc $n" > "$TMP/l1-$2.res"
}
T0=$(date +%s%3N)
land_loop "$WA" A & p1=$!; land_loop "$WB" B & p2=$!; land_loop "$WC" C & p3=$!
wait "$p1" "$p2" "$p3"
T1=$(date +%s%3N)
firsts=$(cat "$TMP"/l1-A.res "$TMP"/l1-B.res "$TMP"/l1-C.res | awk '{print $1}' | sort | paste -sd' ' -)
lasts=$(cat "$TMP"/l1-A.res "$TMP"/l1-B.res "$TMP"/l1-C.res | awk '{print $2}' | paste -sd' ' -)
check "KEY L1 first attempts: exactly one 0, the others 0 or 10" "0 10 10" "$firsts"
check "L1 every instance lands in the end" "0 0 0" "$lasts"
check "L1(a) three merge commits with Landed-by A, B, C" "A B C" "$(git -C "$R" log --merges --format='%(trailers:key=Landed-by,valueonly)' main | sed '/^$/d' | sort | paste -sd' ' -)"
check "L1(b) shared.txt carries all three contributions" "1 1 1" "$(for v in amber blue cyan; do grep -c "^color=$v$" "$R/shared.txt"; done | paste -sd' ' -)"
ok=0
while IFS= read -r c; do
  by=$(trailer "$R" "$c" Landed-by)
  trailer "$R" "$c" Land-Conflicts | grep '^shared.txt <- ' | grep -oE '\(([ABC])\)' | tr -d '()' | grep -qv "^$by$" && ok=1
done < <(git -C "$R" log --merges --format=%H main)
check "L1(c) a Land-Conflicts trailer names shared.txt and another instance's commit" 1 "$ok"
bad=0
while IFS= read -r c; do [ "$(git -C "$R" rev-parse "$c^{tree}")" = "$(trailer "$R" "$c" Land-Tested-Tree)" ] || bad=$((bad+1)); done < <(git -C "$R" log --merges --format=%H main)
check "L1(d) every merge tree == its Land-Tested-Tree" 0 "$bad"
(cd "$R" && bash test.sh >/dev/null 2>&1); trc=$?
check "L1(e) independent: bash test.sh in the main checkout is green, git status clean" "0:" "$trc:$(git -C "$R" status --porcelain)"
check "L1 three reports name the merge commit, attempts and lock wait" "3:3:3" "$(cat "$TMP"/l1-*.out | grep -c 'merge commit:'):$(cat "$TMP"/l1-*.out | grep -c 'attempts:'):$(cat "$TMP"/l1-*.out | grep -c 'lock wait:')"
echo "     L1 wall time: total $((T1 - T0)) ms for three concurrent instances; per run:"
sed 's/^/       /' "$TMP/l1-times"
fi

# ======================================================================= L2
if sec L2; then
echo "--- L2: no lock is held while an instance resolves a conflict"
R=$(mkfix l2); WA=$(mkwt "$R" "$TMP/l2-wa" wa); WB=$(mkwt "$R" "$TMP/l2-wb" wb); reg L2A "$WA"
setl "$WA" color amber; cm "$WA" a; setl "$WB" color blue; cm "$WB" b
land "$WA"; check "L2 first land; Landed-by from the coord registry when no id is exported" "0:L2A" "$RC:$(trailer "$R" main Landed-by)"
land "$WB"; check "L2 second land stops on the conflict" "10:1" "$RC:$(has 'shared.txt' "$ERR")"
(cd "$R" && bash "$COORD" gate-lock --timeout 1 -- true) >/dev/null 2>&1
check "KEY L2 gate-lock is free while the conflict waits" 0 "$?"
echo 'bot line' >> "$R/notes.md"; t0=$(date +%s)
(cd "$R" && timeout 5 bash "$COORD" commit-lock -- git commit -q -am "bot: during conflict") >/dev/null 2>&1; brc=$?
check "L2 a bot commit under commit-lock in the main checkout finishes within 5 s" "0:1" "$brc:$([ $(( $(date +%s) - t0 )) -le 5 ] && echo 1)"
BOT=$(git -C "$R" rev-parse main)
resolve "$WB"; land "$WB"
check "L2 after resolving, land succeeds on top of the bot commit" "0:0" "$RC:$(git -C "$R" merge-base --is-ancestor "$BOT" main; echo $?)"
fi

# ======================================================================= race / busy
if sec race; then
echo "--- race: the target moves after the gate, before the fast-forward (barrier hook)"
R=$(mkfix race); WA=$(mkwt "$R" "$TMP/race-wa" wa); setl "$WA" size 11; cm "$WA" a
mk_hook "$TMP/hook-race" once
HOOK_MAIN="$R" LAND_TEST_HOOK="$TMP/hook-race" land "$WA"
BOT=$(git -C "$R" log --format=%H --grep '^bot: notes' -1 main)
check "KEY race: main moved before the ff -> retry and land" "0:2:0" "$RC:$(printf '%s' "$OUT" | sed -n 's/^  attempts: *//p'):$(git -C "$R" merge-base --is-ancestor "${BOT:-none}" main 2>/dev/null; echo $?)"
check "race: the bot commit survives and main carries the branch" "0:1" "$(git -C "$R" merge-base --is-ancestor wa main; echo $?):$(grep -c '^size=11$' "$R/shared.txt")"
M=$(git -C "$R" rev-parse main); land "$WA"
check "race: landing again (nothing new) -> 0, no empty merge, main unchanged" "0:1:$M" "$RC:$(has 'nothing to land' "$ERR"):$(git -C "$R" rev-parse main)"
WB=$(mkwt "$R" "$TMP/race-wb" wb); setl "$WB" color amber; cm "$WB" b
cat > "$TMP/hook-after" <<'EOF'
#!/usr/bin/env bash
[ "$1" = after-ff ] || exit 0
echo "bot after" >> "$HOOK_MAIN/notes.md"; git -C "$HOOK_MAIN" commit -q -am "bot: right after the ff"
EOF
HOOK_MAIN="$R" LAND_TEST_HOOK="$TMP/hook-after" land "$WB"
check "race: a bot commit right after the ff does not turn success into an error" "0:0:0" "$RC:$(git -C "$R" merge-base --is-ancestor wb main; echo $?):$(has 'INTERNAL' "$ERR")"
fi

if sec busy; then
echo "--- busy: the target moves on every attempt -> 11 target busy"
R=$(mkfix busy); WA=$(mkwt "$R" "$TMP/busy-wa" wa); setl "$WA" size 12; cm "$WA" a
mk_hook "$TMP/hook-busy" always
HOOK_MAIN="$R" LAND_TEST_HOOK="$TMP/hook-busy" land "$WA"
check "KEY busy: exit 11 after 5 attempts, branch not on main" "11:1:5:1" "$RC:$(has 'target busy' "$ERR"):$(wc -l < "$TMP/hook-busy.count" | tr -d ' '):$(git -C "$R" merge-base --is-ancestor wa main; echo $?)"
check "busy: no merge commit on main" 0 "$(git -C "$R" log --merges --oneline main | wc -l | tr -d ' ')"
fi

if sec receipt; then
echo "--- receipt: a suite with a green receipt for the landed content is not re-run (cmd with a backslash)"
R=$(mkfix rc '{"suites":[{"name":"unit","cmd":"[ x\\\\y != z ] && bash test.sh","paths":["*.sh","shared.txt"]}],"code_globs":["*.sh"]}')
WA=$(mkwt "$R" "$TMP/rc-wa" wa); WB=$(mkwt "$R" "$TMP/rc-wb" wb)
setl "$WA" size 22; cm "$WA" a; echo 'doc' >> "$WB/notes.md"; cm "$WB" b
land "$WA"; check "receipt: first land runs the suite" "0:1" "$RC:$(has 'unit (ran green)' "$OUT")"
land "$WB"; check "KEY receipt: second land (suite paths untouched) reuses the green receipt" "0:1" "$RC:$(has 'unit (green receipt for this tree)' "$OUT")"
fi

# ======================================================================= L3
if sec L3; then
echo "--- L3: semantic conflict (rename vs a new caller) — no text conflict, the suite catches it"
R=$(mkfix l3); WX=$(mkwt "$R" "$TMP/l3-x" x); WY=$(mkwt "$R" "$TMP/l3-y" y)
sed -i 's/greet/hello/g' "$WX/lib.sh" "$WX/app.sh"; cm "$WX" "rename greet -> hello"
printf 'greet y >/dev/null\n' > "$WY/use.sh"; cm "$WY" "new caller of greet"
(cd "$WY" && bash test.sh >/dev/null 2>&1); check "L3 Y alone is green" 0 "$?"
land "$WX"; check "L3 X lands" 0 "$RC"
M=$(git -C "$R" rev-parse main); MT=$(git -C "$R" rev-parse 'main^{tree}')
land "$WY"
TY=$(git -C "$WY" rev-parse 'HEAD^{tree}')
check "KEY L3 semantic conflict: Y -> 12" 12 "$RC"
check "L3 main HEAD and tree unchanged, Y not on main, a red receipt for Y's tree exists" "$M:$MT:1:1" \
  "$(git -C "$R" rev-parse main):$(git -C "$R" rev-parse 'main^{tree}'):$(git -C "$R" merge-base --is-ancestor y main; echo $?):$([ "$(red_receipts "$TY")" -ge 1 ] && echo 1)"
fi

# ======================================================================= L4 / staged / L5
if sec L4; then
echo "--- L4: dirty files in the main checkout"
R=$(mkfix l4); WA=$(mkwt "$R" "$TMP/l4-wa" wa); setl "$WA" size 13; cm "$WA" a
echo 'dirty=1' >> "$R/shared.txt"; cp "$R/shared.txt" "$TMP/l4-dirty"; M=$(git -C "$R" rev-parse main)
land "$WA"
check "KEY L4 dirty overlapping file -> 13" "13:$M:0" "$RC:$(git -C "$R" rev-parse main):$(cmp -s "$R/shared.txt" "$TMP/l4-dirty"; echo $?)"
git -C "$R" checkout -q -- shared.txt
echo 'mine' >> "$R/notes.md"; cp "$R/notes.md" "$TMP/l4-notes"
land "$WA"
check "L4 dirty unrelated file -> 0, the file kept byte for byte" "0:0:0" "$RC:$(cmp -s "$R/notes.md" "$TMP/l4-notes"; echo $?):$(git -C "$R" merge-base --is-ancestor wa main; echo $?)"
fi

if sec staged; then
echo "--- staged: staged changes in the main checkout -> 13 naming them"
R=$(mkfix st); WA=$(mkwt "$R" "$TMP/st-wa" wa); setl "$WA" size 14; cm "$WA" a
echo 'staged' >> "$R/notes.md"; git -C "$R" add notes.md; M=$(git -C "$R" rev-parse main)
nrc=$(ls "$XDG_CACHE_HOME"/claude-subteams/receipts/*/*-suite-*.json 2>/dev/null | wc -l)
land "$WA"
check "KEY staged change in main -> 13 fast (before rebase and suites), file named, ref unchanged" "13:1:$M:$nrc:0" \
  "$RC:$(has 'notes.md' "$ERR"):$(git -C "$R" rev-parse main):$(ls "$XDG_CACHE_HOME"/claude-subteams/receipts/*/*-suite-*.json 2>/dev/null | wc -l):$(has 'run unit' "$ERR")"
check "staged: the staged change is still staged" "notes.md" "$(git -C "$R" diff --cached --name-only)"
git -C "$R" reset -q -- notes.md
git -C "$R" rev-parse HEAD > "$(git -C "$R" rev-parse --absolute-git-dir)/CHERRY_PICK_HEAD"
land "$WA"
check "staged: a git operation in progress in main -> 13" "13:1:$M" "$RC:$(has 'cherry-pick' "$ERR"):$(git -C "$R" rev-parse main)"
rm -f "$(git -C "$R" rev-parse --absolute-git-dir)/CHERRY_PICK_HEAD"
cat > "$TMP/hook-stage" <<'EOF'
#!/usr/bin/env bash
[ "$1" = before-commit-lock ] || exit 0
echo 'late' >> "$HOOK_MAIN/notes.md"; git -C "$HOOK_MAIN" add notes.md
EOF
HOOK_MAIN="$R" LAND_TEST_HOOK="$TMP/hook-stage" land "$WA"
check "staged: staged after the preflight -> 13 from the check under commit-lock" "13:1:$M" "$RC:$(has 'STAGED' "$ERR"):$(git -C "$R" rev-parse main)"
git -C "$R" reset -q -- notes.md; git -C "$R" checkout -q -- notes.md
fi

if sec L5; then
echo "--- L5: the main checkout is not on the target"
R=$(mkfix l5); WA=$(mkwt "$R" "$TMP/l5-wa" wa); setl "$WA" size 15; cm "$WA" a
git -C "$R" checkout -q -b side; M=$(git -C "$R" rev-parse main)
land "$WA"
check "KEY L5 main checkout on another branch -> 13, nothing moved" "13:$M" "$RC:$(git -C "$R" rev-parse main)"
land "$WA" --into side
check "L5 --into side (the checked-out branch) lands into side, main untouched" "0:$M:0" "$RC:$(git -C "$R" rev-parse main):$(git -C "$R" merge-base --is-ancestor wa side; echo $?)"
git -C "$R" checkout -q main
fi

# ======================================================================= L6
if sec L6; then
echo "--- L6: test weakening needs a justification"
R=$(mkfix l6); WA=$(mkwt "$R" "$TMP/l6-wa" wa); WB=$(mkwt "$R" "$TMP/l6-wb" wb)
cp "$FIX/l6/skip.test.js" "$WA/tests/skip.test.js"; cm "$WA" "add a skipped test"
M=$(git -C "$R" rev-parse main)
land "$WA"
check "KEY L6 skip marker without justification -> 14, main untouched" "14:1:$M" "$RC:$(has 'skip-marker' "$ERR"):$(git -C "$R" rev-parse main)"
land "$WA" --justify "flaky, BL-7"
check "L6 --justify lands, reason and finding id in the trailers and the report" "0:flaky, BL-7:1:1" \
  "$RC:$(trailer "$R" main Test-Change-Justified):$(trailer "$R" main Test-Weakening | grep -c '^skip-marker:'):$(has 'justification: flaky, BL-7' "$OUT")"
git -C "$WB" rm -q tests/extra.test.js; cm "$WB" "drop a test"
land "$WB"
check "L6 deleted test file -> 14" "14:1" "$RC:$(has 'test-deleted' "$ERR")"
GIT_AUTHOR_NAME=t git -C "$WB" commit -q --allow-empty -m "explain" -m "Test-Change-Justified: obsolete case, BL-8"
land "$WB"
check "L6 a Test-Change-Justified trailer in the branch counts as the justification" "0:obsolete case, BL-8" "$RC:$(trailer "$R" main Test-Change-Justified)"
fi

# ======================================================================= L7 / claims
if sec L7; then
echo "--- L7: the coord.sh flag trap — no CLAUDE_SUBTEAMS_MULTI_INSTANCE, red suite"
R=$(mkfix l7); WA=$(mkwt "$R" "$TMP/l7-wa" wa); printf 'bad line\n' >> "$WA/shared.txt"; cm "$WA" red
M=$(git -C "$R" rev-parse main)
(cd "$WA" && env -u CLAUDE_SUBTEAMS_MULTI_INSTANCE bash "$LAND") >"$TMP/l.out" 2>"$TMP/l.err"; RC=$?; ERR=$(cat "$TMP/l.err")
check "KEY L7 flag unset + red suite -> 12 (not 0), the suite really ran" "12:$M:0:1" \
  "$RC:$(git -C "$R" rev-parse main):$(has 'gate did not run' "$ERR"):$([ "$(red_receipts "$(git -C "$WA" rev-parse 'HEAD^{tree}')")" -ge 1 ] && echo 1)"
WB=$(mkwt "$R" "$TMP/l7-wb" wb); setl "$WB" size 16; cm "$WB" green
(cd "$WB" && env -u CLAUDE_SUBTEAMS_MULTI_INSTANCE bash "$LAND") >/dev/null 2>&1
check "L7 flag unset + green -> 0" 0 "$?"
fi

if sec claims; then
echo "--- claims: CLAUDE_SUBTEAMS_MULTI_INSTANCE=claims — land works the same"
R=$(mkfix cl); WA=$(mkwt "$R" "$TMP/cl-wa" wa); setl "$WA" size 17; cm "$WA" a
(cd "$WA" && CLAUDE_SUBTEAMS_MULTI_INSTANCE=claims bash "$LAND") >/dev/null 2>&1
check "claims mode -> 0" 0 "$?"
fi

# ======================================================================= L9 / preflight
if sec L9; then
echo "--- L9 / preflight -> 16"
mkdir -p "$TMP/nogit"; land "$TMP/nogit"
check "KEY L9 not a git repository -> 16 with a clear text" "16:1" "$RC:$(has 'not inside a git repository' "$ERR")"
mkdir -p "$TMP/unborn"; git -C "$TMP/unborn" init -q -b main; land "$TMP/unborn"
check "L9 unborn HEAD -> 16" 16 "$RC"
R=$(mkfix pf); land "$R"
check "preflight: the main checkout itself -> 16" "16:1" "$RC:$(has 'not a linked worktree' "$ERR")"
WA=$(mkwt "$R" "$TMP/pf-wa" wa); echo x > "$WA/untracked.txt"; land "$WA"
check "preflight: untracked file in the worktree -> 16" "16:1" "$RC:$(has 'untracked.txt' "$ERR")"
rm -f "$WA/untracked.txt"
land "$WA" --into nosuch; check "preflight: unknown target -> 16" 16 "$RC"
WB=$(mkwt "$R" "$TMP/pf-wb" wb); WC=$(mkwt "$R" "$TMP/pf-wc" wc)
setl "$WB" color blue; cm "$WB" b; setl "$WC" color cyan; cm "$WC" c
land "$WB"; land "$WC"; check "preflight: conflict -> 10" 10 "$RC"
land "$WC"; check "preflight: unresolved rebase in progress -> 16" "16:1" "$RC:$(has 'in progress' "$ERR")"
(cd "$WC" && git rebase --abort)
land "$WA" --prune; check "usage: --prune without --dry-run -> 64" 64 "$RC"
land "$WA" --verify-main; check "usage: --verify-main is cut -> 64" 64 "$RC"
fi

# ======================================================================= L10 / pid
if sec L10; then
echo "--- L10: conflict in code -> fresh agent receipts required"
R=$(mkfix l10); WA=$(mkwt "$R" "$TMP/l10-wa" wa)
awk 'BEGIN{print "farewell() {"; for(i=1;i<=12;i++) print "  : step " i; print "}"}' >> "$WA/lib.sh"; cm "$WA" "add farewell"
printf 'wave() { echo hi; }\n' >> "$R/lib.sh"; git -C "$R" commit -q -am "main: add wave"
TIP0=$(git -C "$WA" rev-parse HEAD); JF="$(git -C "$WA" rev-parse --absolute-git-dir)/subteams-land.json"
cat > "$TMP/hook-journal" <<EOF
#!/usr/bin/env bash
[ "\$1" = attempt-start ] && [ ! -e "$TMP/journal-at-start" ] && cp "$JF" "$TMP/journal-at-start"
exit 0
EOF
LAND_TEST_HOOK="$TMP/hook-journal" land "$WA"; check "L10 conflict in lib.sh -> 10" "10:1" "$RC:$(has 'lib.sh' "$ERR")"
check "KEY journal: written before the rebase (orig tip, fingerprint), conflict recorded" "$TIP0:1:$TIP0:true:lib.sh" \
  "$(jq -r .orig_tip "$TMP/journal-at-start" 2>/dev/null):$(jq -r '.orig_fingerprint | length > 10' "$TMP/journal-at-start" 2>/dev/null | sed 's/true/1/'):$(jq -r .orig_tip "$JF"):$(jq -r .conflict_pending "$JF"):$(jq -r '.conflicts[0].file' "$JF")"
resolve "$WA"
land "$WA"
check "KEY L10 resolved code conflict without a test-engineer receipt -> 15" "15:1" "$RC:$(has 'test-engineer' "$ERR")"
land "$WA"; check "L10 the verdict survives a rerun -> 15 again" 15 "$RC"
t0=$(date +%s); bash "$TESTS" --root "$WA" run unit >/dev/null 2>&1; t1=$(date +%s)
T=$(git -C "$WA" rev-parse 'HEAD^{tree}'); H=$(git -C "$WA" rev-parse HEAD)
(. "$LIB"; tc_receipt_write "$WA" "{\"type\":\"te\",\"status\":\"pass\",\"tree\":\"$T\",\"head\":\"$H\",\"t_start\":$t0,\"t_end\":$t1}" >/dev/null)
land "$WA"
check "L10 with a te receipt on T -> 0, Land-Conflicts names lib.sh" "0:1" "$RC:$(trailer "$R" main Land-Conflicts | grep -c '^lib.sh <- ')"
fi

if sec pid; then
echo "--- pid: agent receipts survive a rebase that keeps the patch-id"
R=$(mkfix pid); WA=$(mkwt "$R" "$TMP/pid-wa" wa)
awk 'BEGIN{print "big() {"; for(i=1;i<=15;i++) print "  : step " i; print "}"}' > "$WA/big.sh"; cm "$WA" "add big.sh"
echo 'unrelated' >> "$R/notes.md"; git -C "$R" commit -q -am "main: notes"
land "$WA"
check "KEY pid: clean rebase, same patch-id -> 0 without a new te receipt" 0 "$RC"
M0=$(git -C "$R" rev-parse 'main^1'); T=$(git -C "$R" rev-parse 'main^{tree}')
req=$(cd "$WA" && . "$LIB" && tc_contract_load "$WA" "rev:$M0" && tc_requirements "$WA" "$T" "$M0" "$TC_CONTRACT_JSON" "$TC_CONTRACT_SHA" && echo "$TC_REQ_OK")
check "pid: control — the same content WOULD need test-engineer if checked (TC_REQ_OK=0)" 0 "$req"
fi

# ======================================================================= L10b / zero / nocontract
if sec L10b; then
echo "--- L10b: the branch flips its suite to opt-in and adds red code — the target's contract decides"
R=$(mkfix l10b); WA=$(mkwt "$R" "$TMP/l10b-wa" wa)
ctr "$WA/CLAUDE.md" '{"suites":[{"name":"unit","cmd":"bash test.sh","run":"opt-in","paths":["*.sh","shared.txt"]},{"name":"lint","cmd":"true"}],"code_globs":["*.sh"]}'
cm "$WA" "contract: unit opt-in"; printf 'bad line\n' >> "$WA/shared.txt"; cm "$WA" "red"
M=$(git -C "$R" rev-parse main)
land "$WA"
check "L10b contract change without justification -> 14" "14:1:$M" "$RC:$(has 'contract-change' "$ERR"):$(git -C "$R" rev-parse main)"
land "$WA" --justify "migrating suites"
check "KEY L10b justified opt-in flip still runs the target suite -> 12" "12:$M" "$RC:$(git -C "$R" rev-parse main)"
fi

if sec zero; then
echo "--- zero: a contract with no run:auto suite -> 12 nothing to check"
R=$(mkfix zero '{"suites":[{"name":"unit","cmd":"bash test.sh","run":"opt-in"}]}'); WA=$(mkwt "$R" "$TMP/zero-wa" wa); setl "$WA" size 18; cm "$WA" a
land "$WA"; check "KEY zero suites under a contract -> 12" "12:1" "$RC:$(has 'nothing to check' "$ERR")"
R=$(mkfix noctr none); WA=$(mkwt "$R" "$TMP/noctr-wa" wa); setl "$WA" size 19; cm "$WA" a
land "$WA"; check "no contract, nothing discovered -> 0 with a warning" "0:1" "$RC:$(has 'WARNING' "$ERR")"
fi

if sec timeout; then
echo "--- timeout: gate-lock held by someone else -> 75"
R=$(mkfix to); WA=$(mkwt "$R" "$TMP/to-wa" wa); setl "$WA" size 20; cm "$WA" a
(cd "$R" && exec bash "$COORD" gate-lock -- bash -c ': > "$1"; sleep 30' _ "$TMP/to-held") >/dev/null 2>&1 & hp=$!; PIDS="$PIDS $hp"
n=0; until [ -e "$TMP/to-held" ] || [ "$n" -ge 300 ]; do sleep 0.1; n=$((n+1)); done
M=$(git -C "$R" rev-parse main)
land "$WA" --timeout 1
check "KEY timeout: gate-lock busy -> 75, nothing moved" "75:$M" "$RC:$(git -C "$R" rev-parse main)"
pkill -P "$hp" 2>/dev/null; kill "$hp" 2>/dev/null; wait "$hp" 2>/dev/null
fi


# ======================================================================= fix round 1.51
if sec rewind; then
echo "--- rewind: the target is rewound while land waits for commit-lock (re-read under the lock)"
R=$(mkfix rw); echo 'extra' >> "$R/notes.md"; git -C "$R" commit -q -am "main: extra"
WA=$(mkwt "$R" "$TMP/rw-wa" wa); setl "$WA" size 23; cm "$WA" a
cat > "$TMP/hook-rewind" <<'EOF'
#!/usr/bin/env bash
[ "$1" = before-commit-lock ] || exit 0
[ -e "$HOOK_STATE" ] && exit 0; : > "$HOOK_STATE"
git -C "$HOOK_MAIN" reset -q --keep HEAD~1
EOF
HOOK_MAIN="$R" HOOK_STATE="$TMP/rw.done" LAND_TEST_HOOK="$TMP/hook-rewind" land "$WA"
check "KEY rewind: target rewound while waiting for commit-lock -> retry (attempts 2)" "0:2" "$RC:$(printf '%s' "$OUT" | sed -n 's/^  attempts: *//p')"
fi

if sec ffmoved; then
echo "--- ffmoved: the target moves between the re-read and the fast-forward"
R=$(mkfix fm); WA=$(mkwt "$R" "$TMP/fm-wa" wa); setl "$WA" size 24; cm "$WA" a
cat > "$TMP/hook-ff" <<'EOF'
#!/usr/bin/env bash
[ "$1" = before-ff ] || exit 0
[ -e "$HOOK_STATE" ] && exit 0; : > "$HOOK_STATE"
echo "bot ff" >> "$HOOK_MAIN/notes.md"; git -C "$HOOK_MAIN" commit -q -am "bot: at the ff"
[ -n "${HOOK_DIRTY:-}" ] && echo 'half=1' >> "$HOOK_MAIN/shared.txt"
exit 0
EOF
HOOK_MAIN="$R" HOOK_STATE="$TMP/fm.done" LAND_TEST_HOOK="$TMP/hook-ff" land "$WA"
check "KEY ffmoved: ref moved, nothing of the merge touched -> 20 -> retry and land" "0:2:0" "$RC:$(printf '%s' "$OUT" | sed -n 's/^  attempts: *//p'):$(git -C "$R" merge-base --is-ancestor wa main; echo $?)"
WB=$(mkwt "$R" "$TMP/fm-wb" wb); setl "$WB" color amber; cm "$WB" b
HOOK_DIRTY=1 HOOK_MAIN="$R" HOOK_STATE="$TMP/fm2.done" LAND_TEST_HOOK="$TMP/hook-ff" land "$WB"
JF="$(git -C "$WB" rev-parse --absolute-git-dir)/subteams-land.json"
check "KEY ffmoved: ref moved AND a merge file changed in main -> loud 13, recorded in the journal" "13:1:1:shared.txt:1" \
  "$RC:$(has 'partial application' "$ERR"):$(has 'shared.txt' "$ERR"):$(jq -r '.partial_ff[0]' "$JF" 2>/dev/null):$(git -C "$R" merge-base --is-ancestor wb main; echo $?)"
git -C "$R" checkout -q -- shared.txt
cat > "$TMP/hook-leave" <<'EOF'
#!/usr/bin/env bash
[ "$1" = before-ff ] && git -C "$HOOK_MAIN" checkout -q -b elsewhere
exit 0
EOF
M=$(git -C "$R" rev-parse main)
HOOK_MAIN="$R" LAND_TEST_HOOK="$TMP/hook-leave" land "$WB"
check "ffmoved: the main checkout leaves the target right before the ff -> 13, nothing moved" "13:$M" "$RC:$(git -C "$R" rev-parse main)"
git -C "$R" checkout -q main
fi

if sec pin; then
echo "--- pin: the worktree moves after the suites, before commit-tree"
R=$(mkfix pn); WA=$(mkwt "$R" "$TMP/pn-wa" wa); setl "$WA" size 25; cm "$WA" a
cat > "$TMP/hook-pin" <<'EOF'
#!/usr/bin/env bash
[ "$1" = before-commit-tree ] && git -C "$HOOK_WT" commit -q --allow-empty -m "sneaked in"
exit 0
EOF
M=$(git -C "$R" rev-parse main)
HOOK_WT="$WA" LAND_TEST_HOOK="$TMP/hook-pin" land "$WA"
check "KEY pin: HEAD moved past the pinned tip before commit-tree -> 12, nothing landed" "12:$M" "$RC:$(git -C "$R" rev-parse main)"
fi

if sec dfilter; then
echo "--- dfilter: a file deleted on the target after the branch's green receipt forces a re-run"
R=$(mkfix df); WA=$(mkwt "$R" "$TMP/df-wa" wa); printf 'greet z >/dev/null\n' > "$WA/use2.sh"; cm "$WA" "a new caller"
bash "$TESTS" --root "$WA" run unit >/dev/null 2>&1; check "dfilter: green receipt in the branch" 0 "$?"
git -C "$R" rm -q lib.sh; git -C "$R" commit -q -m "bot: drop lib.sh"
M=$(git -C "$R" rev-parse main)
land "$WA"
check "KEY dfilter: receipt not reused across a deletion on the target -> re-run, 12" "12:1:$M" "$RC:$(has 'running' "$ERR"):$(git -C "$R" rev-parse main)"
fi

if sec ignored; then
echo "--- ignored: an ignored file in the main checkout is never overwritten; mergeOptions neutralised"
R=$(mkfix ig); printf 'secret.db\n' >> "$R/.gitignore"; git -C "$R" commit -q -am "ignore secret.db"
WA=$(mkwt "$R" "$TMP/ig-wa" wa)
echo LIVE-DATA > "$R/secret.db"; cp "$R/secret.db" "$TMP/ig-secret"
echo FROM-BRANCH > "$WA/secret.db"; git -C "$WA" add -f secret.db; cm "$WA" "track secret.db"
M=$(git -C "$R" rev-parse main)
land "$WA"
check "KEY ignored: branch tracks a file ignored + present in main -> 13, file byte-identical" "13:$M:0" "$RC:$(git -C "$R" rev-parse main):$(cmp -s "$R/secret.db" "$TMP/ig-secret"; echo $?)"
git -C "$R" config branch.main.mergeOptions --squash
WB=$(mkwt "$R" "$TMP/ig-wb" wb); setl "$WB" size 26; cm "$WB" b
land "$WB"
check "ignored: branch.main.mergeOptions=--squash does not turn the ff into a squash" "0:1:0" \
  "$RC:$(git -C "$R" log -1 --format='%(trailers:key=Landed-by,valueonly)' main | grep -c .):$(git -C "$R" merge-base --is-ancestor wb main; echo $?)"
fi

if sec nocontract; then
echo "--- nocontract: no contract at the target — the suites discovered AT the target decide"
if command -v npm >/dev/null 2>&1; then
R=$(mkfix nc none); printf '{"name":"x","private":true,"scripts":{"test":"bash test.sh"}}\n' > "$R/package.json"
git -C "$R" add -A; git -C "$R" commit -q -m "package.json"
WA=$(mkwt "$R" "$TMP/nc-wa" wa); printf '# P\n\n<!-- subteams:test-suites none -->\n' > "$WA/CLAUDE.md"; printf 'bad line\n' >> "$WA/shared.txt"; cm "$WA" "decline + red"
M=$(git -C "$R" rev-parse main)
land "$WA"; check "nocontract: branch declares none + red -> 14 (contract-change)" "14:1" "$RC:$(has 'contract-change' "$ERR")"
land "$WA" --justify "trying"
check "KEY nocontract: justified, the suite discovered at the target still runs -> 12" "12:$M" "$RC:$(git -C "$R" rev-parse main)"
WB=$(mkwt "$R" "$TMP/nc-wb" wb)
ctr "$WB/CLAUDE.md" '{"suites":[{"name":"unit","cmd":"npm test","run":"opt-in"}]}'; printf 'bad line\n' >> "$WB/shared.txt"; cm "$WB" "opt-in + red"
land "$WB"; check "nocontract: branch adds a contract with fewer auto suites -> 14" "14:1" "$RC:$(has 'contract-change' "$ERR")"
land "$WB" --justify "trying"; check "nocontract: justified opt-in contract still runs the discovered suite -> 12" "12:$M" "$RC:$(git -C "$R" rev-parse main)"
WC=$(mkwt "$R" "$TMP/nc-wc" wc); setl "$WC" size 27; cm "$WC" green
land "$WC"; check "nocontract: green branch lands, the discovered suite ran" "0:1" "$RC:$(has 'test (ran green)' "$OUT")"
else echo "SKIP nocontract: npm not installed"; fi
fi

if sec m0paths; then
echo "--- m0paths: a receipt is judged on the target suite's paths, not the branch's"
R=$(mkfix mp); WA=$(mkwt "$R" "$TMP/mp-wa" wa)
ctr "$WA/CLAUDE.md" '{"suites":[{"name":"unit","cmd":"bash test.sh","paths":["*.sh"]}],"code_globs":["*.sh"]}'; cm "$WA" "narrow unit paths"
printf 'greet q >/dev/null\n' > "$WA/use3.sh"; cm "$WA" code
bash "$TESTS" --root "$WA" run unit >/dev/null 2>&1
printf 'bad line\n' >> "$R/shared.txt"; git -C "$R" commit -q -am "bot: shared.txt"
M=$(git -C "$R" rev-parse main)
land "$WA" --justify "narrowing paths"
check "KEY m0paths: branch narrowed the paths, its receipt does not cover M0's paths -> run, 12" "12:$M" "$RC:$(git -C "$R" rev-parse main)"
fi

if sec args; then
echo "--- args: --justify validation, commit-lock wait bound"
R=$(mkfix ar); WA=$(mkwt "$R" "$TMP/ar-wa" wa); cp "$FIX/l6/skip.test.js" "$WA/tests/skip.test.js"; cm "$WA" skip
land "$WA" --justify --into; check "args: option-shaped --justify -> 64" 64 "$RC"
land "$WA" --justify "   "; check "args: blank --justify -> 64" 64 "$RC"
land "$WA" "--justify=flaky, BL-9"; check "args: --justify=<reason> works" "0:flaky, BL-9" "$RC:$(trailer "$R" main Test-Change-Justified)"
WB=$(mkwt "$R" "$TMP/ar-wb" wb); setl "$WB" size 28; cm "$WB" b
(cd "$R" && exec bash "$COORD" commit-lock -- bash -c ': > "$1"; sleep 30' _ "$TMP/cl-held") >/dev/null 2>&1 & hp=$!; PIDS="$PIDS $hp"
n=0; until [ -e "$TMP/cl-held" ] || [ "$n" -ge 300 ]; do sleep 0.1; n=$((n+1)); done
M=$(git -C "$R" rev-parse main)
LAND_COMMIT_LOCK_TIMEOUT=1 land "$WB"
check "KEY args: commit-lock held -> 75 after the bound, nothing moved" "75:$M" "$RC:$(git -C "$R" rev-parse main)"
pkill -P "$hp" 2>/dev/null; kill "$hp" 2>/dev/null; wait "$hp" 2>/dev/null
n=0; while [ "$n" -lt 20 ]; do sleep 0.1; n=$((n+1)); done
check "args: no late fast-forward after the timed-out wait" "$M" "$(git -C "$R" rev-parse main)"
fi

if sec runner; then
echo "--- runner: the branch rewrites the script a target suite runs -> runner-change"
R=$(mkfix rn '{"suites":[{"name":"unit","cmd":"bash test.sh","paths":["*.sh","shared.txt"]}],"code_globs":["*.sh"]}')
WA=$(mkwt "$R" "$TMP/rn-wa" wa); printf 'exit 0\n' > "$WA/test.sh"; printf 'bad line\n' >> "$WA/shared.txt"; cm "$WA" "gut the runner"
M=$(git -C "$R" rev-parse main)
land "$WA"
check "KEY runner: suite script rewritten by the branch -> 14 (runner-change), main untouched" "14:1:$M" "$RC:$(has 'runner-change' "$ERR"):$(git -C "$R" rev-parse main)"
fi

# ======================================================================= prune
if sec prune; then
echo "--- prune --dry-run: lists candidates and reasons, changes nothing"
R=$(mkfix pr)
P1=$(mkwt "$R" "$TMP/pr-merged" pmerged)
P2=$(mkwt "$R" "$TMP/pr-dirty" pdirty); echo u > "$P2/u.txt"
P3=$(mkwt "$R" "$TMP/pr-unmerged" punmerged); setl "$P3" size 21; cm "$P3" u
P4=$(mkwt "$R" "$TMP/pr-live" plive); reg LIVE "$P4"
P5=$(mkwt "$R" "$TMP/pr-lockalive" plockalive); sleep 900 & lp=$!; PIDS="$PIDS $lp"; git -C "$R" worktree lock --reason "claude pid $lp" "$P5"
P6=$(mkwt "$R" "$TMP/pr-lockdead" plockdead); sleep 0 & dp=$!; wait "$dp"; git -C "$R" worktree lock --reason "claude pid $dp" "$P6"
before="$(git -C "$R" worktree list --porcelain)|$(git -C "$R" branch)"
land "$R" --prune --dry-run
line() { printf '%s\n' "$OUT" | grep -F "$1 (" | awk '{print $1}'; }
check "KEY prune: merged clean -> candidate" candidate "$(line "$P1")"
check "prune: untracked file -> keep (dirty)" "keep:1" "$(line "$P2"):$(printf '%s' "$OUT" | grep -F "$P2" | grep -c dirty)"
check "prune: unmerged -> keep" "keep:1" "$(line "$P3"):$(printf '%s' "$OUT" | grep -F "$P3" | grep -c 'not merged')"
check "prune: live registered instance -> keep" "keep:1" "$(line "$P4"):$(printf '%s' "$OUT" | grep -F "$P4" | grep -c 'live instance')"
check "prune: locked by a live pid -> keep" "keep:1" "$(line "$P5"):$(printf '%s' "$OUT" | grep -F "$P5" | grep -c 'live pid')"
check "prune: locked by a dead pid -> candidate" candidate "$(line "$P6")"
check "prune: --dry-run changes nothing (worktree list, branches)" "$before" "$(git -C "$R" worktree list --porcelain)|$(git -C "$R" branch)"
fi

# ======================================================================= detector
if sec detector; then
echo "--- check-test-weakening: one fixture per rule and per false alarm"
for d in "$FIX"/weakening/*/; do
  c=$(basename "$d"); exp=$(cat "$d/expect"); r="$TMP/w-$c"
  mkdir -p "$r" && git -C "$r" init -q -b main
  cp -R "$d/before/." "$r/"; git -C "$r" add -A; git -C "$r" commit -q --allow-empty -m before
  git -C "$r" rm -rq --ignore-unmatch . ; cp -R "$d/after/." "$r/" 2>/dev/null; git -C "$r" add -A; git -C "$r" commit -q --allow-empty -m after
  js=$(cd "$r" && bash "$WEAK" HEAD~1 HEAD --json); wrc=$?
  got=$(printf '%s' "$js" | jq -r '[.findings[].rule] | unique | join(",")'); [ -n "$got" ] || got=clean
  check "detector $c" "$exp:$([ "$exp" = clean ] && echo 0 || echo 1)" "$got:$wrc"
done
r="$TMP/w-skip-js"; git -C "$r" branch -q tip HEAD; git -C "$r" checkout -q -b other HEAD~1
echo 'x' > "$r/other.txt"; git -C "$r" add -A; git -C "$r" commit -q -m other
id1=$(cd "$r" && bash "$WEAK" other tip --json | jq -r '.findings[].id')
git -C "$r" checkout -q tip; git -C "$r" rebase -q other >/dev/null 2>&1
id2=$(cd "$r" && bash "$WEAK" other tip --json | jq -r '.findings[].id')
check "KEY detector ids are stable across a rebase" "1:$id1" "$([ -n "$id1" ] && echo 1):$id2"
(cd "$r" && bash "$WEAK" other tip) >/dev/null; check "detector text mode exit 1 on findings" 1 "$?"
(cd "$r" && bash "$WEAK" nosuch tip) >/dev/null 2>&1; check "detector unknown revision -> 2" 2 "$?"
fi

echo "PASS: $PASSES  FAIL: $FAILS"
[ "$FAILS" -eq 0 ]
