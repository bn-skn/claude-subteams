#!/usr/bin/env bash
# test-codex-run.sh — regression for scripts/codex/run.sh (GPT cross-review runner).
# A fake `codex` in a temp dir sits first on PATH; children run under `env -u BASH_ENV`
# (BASH_ENV can re-prepend the directory of the real codex in every child bash).
# Includes a built-in negative control: a copy of run.sh with the stdin redirect removed
# must be caught by the stdin check. Standalone: temp dir only, no network, no real codex call.
# Usage: bash scripts/test-codex-run.sh   (exit 0 = all PASS, else 1)
set -u
unset CROSS_REVIEW_MODEL CROSS_REVIEW_EFFORT CROSS_REVIEW_TIMEOUT

DIR="$(cd "$(dirname "$0")/.." && pwd)"
RUN="$DIR/scripts/codex/run.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-codex-run-XXXXXX") || exit 1
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/bin" "$TMP/nocodex"

# Fake codex. STUB_LOGIN=fail → login status fails; STUB_MODE=valid|invalid|empty|fail|sleep for exec.
# Logs: argv.log (exec argv except the prompt, one per line), prompt.txt (last arg), stdin.log, stdin-tty.
cat > "$TMP/bin/codex" <<'STUB'
#!/usr/bin/env bash
if [ "${1:-}" = login ]; then
  if [ "${STUB_LOGIN:-ok}" = ok ]; then echo "Logged in using test" >&2; exit 0; fi
  echo "Not logged in" >&2; exit 1
fi
[ -t 0 ] && echo tty > "$STUB_DIR/stdin-tty" || echo notty > "$STUB_DIR/stdin-tty"
cat > "$STUB_DIR/stdin.log"
: > "$STUB_DIR/argv.log"; OUT=""; prev=""
while [ "$#" -gt 1 ]; do
  printf '%s\n' "$1" >> "$STUB_DIR/argv.log"
  [ "$prev" = -o ] && OUT="$1"
  prev="$1"; shift
done
printf '%s' "$1" > "$STUB_DIR/prompt.txt"
CR='{"findings":[],"other_findings":[],"summary":"ok"}'
DA='{"challenges":[],"other_findings":[],"what_looks_solid":"x","summary":"ok"}'
case "${STUB_MODE:-valid}" in
  valid)   case "$1" in *"challenging architectural"*) printf '%s' "$DA" ;; *) printf '%s' "$CR" ;; esac > "$OUT" ;;
  crkeys)  printf '%s' "$CR" > "$OUT" ;;
  invalid) printf '{"findings":[' > "$OUT" ;;
  nokeys)  printf '{}' > "$OUT" ;;
  badtypes) printf '{"findings":null,"other_findings":{},"summary":5}' > "$OUT" ;;
  badone)  printf '{"findings":[],"other_findings":{},"summary":"ok"}' > "$OUT" ;;
  badda)   printf '{"challenges":[],"other_findings":[],"what_looks_solid":[],"summary":"ok"}' > "$OUT" ;;
  multi)   printf '%s %s' "$CR" "$CR" > "$OUT" ;;
  empty)   : > "$OUT" ;;
  fail)    echo "boom" >&2; exit 7 ;;
  sleep)   sleep 5 ;;
esac
exit 0
STUB
chmod +x "$TMP/bin/codex"
ln -s "$(command -v jq)" "$TMP/nocodex/jq"

FAILS=0
check() { # <name> <expected> <actual>
  if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: expected [$2] got [$3]"; FAILS=$((FAILS+1)); fi
}
has() { grep -qF -- "$2" "$1" 2>/dev/null && echo yes || echo no; }
# run <script> [VAR=val ...] -- <args...> ; stdin of run.sh is a non-empty pipe (SENTINEL) so a leak is visible
run() {
  local script="$1"; shift; local envs=()
  while [ "$1" != -- ]; do envs+=("$1"); shift; done; shift
  rm -f "$TMP"/argv.log "$TMP"/prompt.txt "$TMP"/stdin.log "$TMP"/stdin-tty
  printf 'SENTINEL-STDIN\n' | env -u BASH_ENV PATH="$TMP/bin:$PATH" STUB_DIR="$TMP" ${envs[@]+"${envs[@]}"} \
    bash "$script" "$@" 2>"$TMP/stderr.log"
}
stdin_ok() { # empty + not a tty
  [ "$(cat "$TMP/stdin-tty" 2>/dev/null)" = notty ] && [ -f "$TMP/stdin.log" ] && [ ! -s "$TMP/stdin.log" ] && echo clean || echo leaked
}

# 1. /dev/null invariant + 2. fixed block verbatim + caller target, code-review role
run "$RUN" -- --role code-review --target "TARGET-MARKER-42: git diff --merge-base main" -o "$TMP/out1.json" -C "$TMP" >/dev/null
check "1 valid run rc" 0 $?
check "1 codex stdin is empty and not a tty" clean "$(stdin_ok)"
check "2 prompt has bug class 4 verbatim" yes "$(has "$TMP/prompt.txt" "4. Spec-vs-implementation drift: code that appears to match the requirement but silently diverges under inputs the spec author did not consider")"
check "2 prompt has caller target" yes "$(has "$TMP/prompt.txt" "TARGET-MARKER-42: git diff --merge-base main")"
check "2 target sits after the fixed block" yes "$(awk '/Return ONLY valid JSON/{r=NR} /TARGET-MARKER-42/{t=NR} END{print (r && t > r) ? "yes" : "no"}' "$TMP/prompt.txt")"
check "3 valid JSON lands in -o" '{"findings":[],"other_findings":[],"summary":"ok"}' "$(cat "$TMP/out1.json" 2>/dev/null)"
check "flags: read-only sandbox" yes "$(has "$TMP/argv.log" "read-only")"
check "flags: --output-schema" yes "$(has "$TMP/argv.log" "--output-schema")"
check "flags: -C passed through" "$TMP" "$(awk 'p{print; exit} $0=="-C"{p=1}' "$TMP/argv.log")"
check "4 effort unset -> no effort flag" no "$(has "$TMP/argv.log" "model_reasoning_effort")"
check "model unset -> no -m" no "$(grep -qx -- -m "$TMP/argv.log" && echo yes || echo no)"

# 2. devils-advocate role: six lenses verbatim + target from file
printf 'PLAN-MARKER-7: the plan at docs/plans/x.md\n' > "$TMP/target.txt"
run "$RUN" -- --role devils-advocate --target-file "$TMP/target.txt" >"$TMP/stdout2.json"
check "2 devils-advocate rc" 0 $?
check "2 prompt has lens 6 verbatim" yes "$(has "$TMP/prompt.txt" "6. Alternative design lineage: What would this look like designed under a purely functional, event-sourced, or actor-model philosophy?")"
check "2 prompt has lens 2 verbatim" yes "$(has "$TMP/prompt.txt" "2. Implicit contract assumptions: What does this interface silently promise that it cannot guarantee?")"
check "2 prompt has target from file" yes "$(has "$TMP/prompt.txt" "PLAN-MARKER-7: the plan at docs/plans/x.md")"
check "3 no -o -> JSON on stdout" '{"challenges":[],"other_findings":[],"what_looks_solid":"x","summary":"ok"}' "$(cat "$TMP/stdout2.json")"

# 4. effort / model set -> flags passed
run "$RUN" CROSS_REVIEW_EFFORT=high CROSS_REVIEW_MODEL=some-model -- --role code-review --target t >/dev/null
check "4 effort set -> model_reasoning_effort=high passed" yes "$(grep -qx 'model_reasoning_effort=high' "$TMP/argv.log" && echo yes || echo no)"
check "model set -> -m some-model passed" yes "$(grep -A1 -x -- -m "$TMP/argv.log" | grep -qx some-model && echo yes || echo no)"
check "stderr reports resolved model/effort" yes "$(has "$TMP/stderr.log" "model=some-model effort=high")"

# 3. unavailable classes
NOPATH="$TMP/nocodex:/usr/bin:/bin"
if env -u BASH_ENV PATH="$NOPATH" bash -c 'command -v codex' >/dev/null 2>&1; then
  echo "FAIL 3 test setup: codex still reachable on the stripped PATH ($NOPATH)"; FAILS=$((FAILS+1))
else
  env -u BASH_ENV PATH="$NOPATH" bash "$RUN" --role code-review --target t >/dev/null 2>"$TMP/stderr.log"
  check "3 codex missing -> exit 3" 3 $?
fi
run "$RUN" STUB_LOGIN=fail -- --role code-review --target t >/dev/null
check "3 not authenticated -> exit 4" 4 $?
run "$RUN" STUB_MODE=fail -- --role code-review --target t -o "$TMP/out-fail.json" >/dev/null
check "3 codex non-zero -> exit 5" 5 $?
check "3 failed run leaves no -o file" no "$([ -e "$TMP/out-fail.json" ] && echo yes || echo no)"
run "$RUN" STUB_MODE=invalid -- --role code-review --target t -o "$TMP/out-bad.json" >/dev/null
check "3 invalid JSON -> exit 6" 6 $?
check "3 invalid run leaves no -o file" no "$([ -e "$TMP/out-bad.json" ] && echo yes || echo no)"
run "$RUN" STUB_MODE=empty -- --role code-review --target t >/dev/null
check "3 empty output -> exit 6" 6 $?
run "$RUN" STUB_MODE=nokeys -- --role code-review --target t >/dev/null
check "3 object without role keys -> exit 6" 6 $?
run "$RUN" STUB_MODE=multi -- --role code-review --target t >/dev/null
check "3 two JSON values -> exit 6" 6 $?
run "$RUN" STUB_MODE=crkeys -- --role devils-advocate --target t >/dev/null
check "3 code-review keys under devils-advocate -> exit 6" 6 $?
run "$RUN" STUB_MODE=badtypes -- --role code-review --target t >/dev/null
check "3 role keys with wrong types -> exit 6" 6 $?
run "$RUN" STUB_MODE=badone -- --role code-review --target t >/dev/null
check "3 one array key of wrong type -> exit 6" 6 $?
run "$RUN" STUB_MODE=badda -- --role devils-advocate --target t >/dev/null
check "3 devils-advocate what_looks_solid not a string -> exit 6" 6 $?
# no jq on PATH -> node validates: a valid run passes, wrong types still fail
NODE=$(command -v node 2>/dev/null || true)
if [ -n "$NODE" ]; then
  mkdir "$TMP/nojq"
  for f in /usr/bin/* /usr/local/bin/*; do
    b=$(basename "$f"); [ "$b" = jq ] || [ -e "$TMP/nojq/$b" ] || ln -s "$f" "$TMP/nojq/$b"
  done
  ln -sf "$NODE" "$TMP/nojq/node"
  NJ="$TMP/bin:$TMP/nojq"
  if env -u BASH_ENV PATH="$NJ" bash -c 'command -v jq' >/dev/null 2>&1; then
    echo "FAIL nojq test setup: jq still reachable"; FAILS=$((FAILS+1))
  else
    printf 'SENTINEL-STDIN\n' | env -u BASH_ENV PATH="$NJ" STUB_DIR="$TMP" bash "$RUN" --role devils-advocate --target t >/dev/null 2>"$TMP/stderr.log"
    check "no jq: node validates a valid run -> 0" 0 $?
    printf 'SENTINEL-STDIN\n' | env -u BASH_ENV PATH="$NJ" STUB_DIR="$TMP" STUB_MODE=badtypes bash "$RUN" --role code-review --target t >/dev/null 2>"$TMP/stderr.log"
    check "no jq: node rejects wrong types -> 6" 6 $?
  fi
fi
if command -v timeout >/dev/null; then
  run "$RUN" STUB_MODE=sleep CROSS_REVIEW_TIMEOUT=1 -- --role code-review --target t >/dev/null
  check "timeout -> exit 124" 124 $?
fi

# usage errors
run "$RUN" -- --role code-review >/dev/null;                              check "usage: no target -> 2" 2 $?
run "$RUN" -- --role code-review --target a --target-file "$TMP/target.txt" >/dev/null; check "usage: two targets -> 2" 2 $?
run "$RUN" -- --role other --target a >/dev/null;                         check "usage: bad role -> 2" 2 $?
run "$RUN" -- --role code-review --target "   " >/dev/null;               check "usage: blank target -> 2" 2 $?
run "$RUN" CROSS_REVIEW_TIMEOUT=00 -- --role code-review --target t >/dev/null; check "usage: zero timeout -> 2" 2 $?
run "$RUN" CROSS_REVIEW_TIMEOUT=18446744073709551617 -- --role code-review --target t >/dev/null; check "usage: overflowing timeout -> 2" 2 $?
run "$RUN" -- --role code-review --target t -o "$TMP" >/dev/null;          check "usage: -o is a directory -> 2" 2 $?
run "$RUN" -- --role code-review --target-file "$TMP/bin" >/dev/null;      check "usage: target-file not a regular file -> 2" 2 $?

# Negative control: run.sh with the stdin redirect stripped from the exec call must be caught by stdin_ok.
MUT="$TMP/run-mutant.sh"
sed 's|"$(cat "$PROMPT_FILE")" < /dev/null|"$(cat "$PROMPT_FILE")"|' "$RUN" > "$MUT"
check "neg-control: mutant differs from run.sh" yes "$(cmp -s "$RUN" "$MUT" && echo no || echo yes)"
check "neg-control: redirect gone from the exec call" 0 "$(grep -c '"$(cat "$PROMPT_FILE")" < /dev/null' "$MUT")"
run "$MUT" -- --role code-review --target t >/dev/null
check "neg-control: stdin check catches the mutant" leaked "$(stdin_ok)"

if [ "$FAILS" -eq 0 ]; then echo "ALL PASS"; else echo "$FAILS FAIL"; exit 1; fi
