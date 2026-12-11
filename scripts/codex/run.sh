#!/usr/bin/env bash
# run.sh — single Codex call for the two GPT cross-review roles, no LLM layer in between.
# The fixed role prompts and JSON schemas live HERE, verbatim; the caller supplies only the TARGET
# (what to review), so the priority bug classes / design dimensions cannot be dropped by a rewrite.
#
# Usage:
#   run.sh --role code-review|devils-advocate (--target "<text>" | --target-file <file>) [-o <outfile>] [-C <repo-root>]
#     --target       what to review, e.g. "the diff `git diff --merge-base main`" / "files src/a.ts, src/b.ts" /
#                    "the plan at docs/plans/x.md". A pointer, not the content: Codex reads the files itself (read-only sandbox).
#     --target-file  same, read from a file
#     -o             write the validated JSON to this file (otherwise stdout); written only on success
#     -C             repo root Codex works in (passed to `codex exec -C`); default: current directory
#
# Environment (all optional):
#   CROSS_REVIEW_MODEL    -m <model> only when set; otherwise Codex config decides
#   CROSS_REVIEW_EFFORT   -c model_reasoning_effort=<level> only when set; otherwise Codex config decides
#   CROSS_REVIEW_TIMEOUT  hard ceiling in seconds for the codex call (default 900)
#
# Exit codes (any non-zero = the caller reports cross-review-unavailable with the stderr reason):
#   0 ok — valid JSON object on stdout / in -o
#   2 usage or environment error (bad flags, empty/unreadable/oversized target, jq missing, cannot write -o)
#   3 codex not on PATH
#   4 codex not authenticated (`codex login status`)
#   5 codex exited non-zero
#   6 codex exited 0 but the output is empty, not exactly one JSON object, or lacks the role's top-level keys
#   124 timeout (CROSS_REVIEW_TIMEOUT reached)
# Diagnostics (resolved model/effort, reason of failure) — always stderr, one line each; the answer — stdout or -o only.
#
# Invariant: every codex call here runs with stdin from /dev/null. Without it `codex exec` blocks forever on
# "Reading additional input from stdin..." when launched from an agent's Bash tool (stdin open, no EOF):
# no error, no output (measured 06.10.2026, ~50 min lost). Hence the prompt goes as an argument, never on stdin.
# The Gemini runner is the opposite (agy-run.sh reads the prompt FROM stdin) — do not copy the redirect there.

set -u

ROLE=""; TARGET=""; TARGET_FILE=""; OUTFILE=""; ROOT=""; HAVE_TARGET=0
die() { echo "codex-run: $2" >&2; exit "$1"; }

while [ "$#" -gt 0 ]; do
  case "$1" in
    --role)        [ "$#" -ge 2 ] || die 2 "--role needs a value"; ROLE="$2"; shift 2 ;;
    --target)      [ "$#" -ge 2 ] || die 2 "--target needs a value"; TARGET="$2"; HAVE_TARGET=$((HAVE_TARGET+1)); shift 2 ;;
    --target-file) [ "$#" -ge 2 ] || die 2 "--target-file needs a value"; TARGET_FILE="$2"; HAVE_TARGET=$((HAVE_TARGET+1)); shift 2 ;;
    -o)            [ "$#" -ge 2 ] || die 2 "-o needs a value"; OUTFILE="$2"; shift 2 ;;
    -C)            [ "$#" -ge 2 ] || die 2 "-C needs a value"; ROOT="$2"; shift 2 ;;
    *)             die 2 "unknown argument: $1" ;;
  esac
done

case "$ROLE" in code-review|devils-advocate) ;; *) die 2 "--role must be code-review or devils-advocate" ;; esac
[ "$HAVE_TARGET" -eq 1 ] || die 2 "give exactly one of --target / --target-file"
if [ -n "$TARGET_FILE" ]; then
  [ -f "$TARGET_FILE" ] && [ -r "$TARGET_FILE" ] || die 2 "target file not a readable regular file: $TARGET_FILE"
  [ "$(wc -c < "$TARGET_FILE")" -le 100000 ] || die 2 "target file too long — pass a pointer, not the content"
  TARGET=$(cat "$TARGET_FILE") || die 2 "cannot read target file: $TARGET_FILE"
fi
[ -n "${TARGET//[[:space:]]/}" ] || die 2 "target is empty"
[ -z "$ROOT" ] || [ -d "$ROOT" ] || die 2 "-C is not a directory: $ROOT"
[ -z "$OUTFILE" ] || [ ! -d "$OUTFILE" ] || die 2 "-o is a directory: $OUTFILE"
TIMEOUT="${CROSS_REVIEW_TIMEOUT:-900}"
case "$TIMEOUT" in (*[!0-9]*|"") die 2 "CROSS_REVIEW_TIMEOUT must be a positive number of seconds" ;; esac
[ "${#TIMEOUT}" -le 6 ] || die 2 "CROSS_REVIEW_TIMEOUT too large (max 6 digits)"
TIMEOUT=$((10#$TIMEOUT))   # "00" / "0900" → plain decimal; 0 would disable GNU timeout
[ "$TIMEOUT" -gt 0 ] || die 2 "CROSS_REVIEW_TIMEOUT must be a positive number of seconds"
VALIDATOR=""
if command -v jq >/dev/null; then VALIDATOR=jq; elif command -v node >/dev/null; then VALIDATOR=node; fi
[ -n "$VALIDATOR" ] || die 2 "neither jq nor node found (needed to validate the JSON output)"

command -v codex >/dev/null || die 3 "codex not on PATH"
TMO=(); command -v timeout >/dev/null && TMO=(timeout -k 10)
if [ "${#TMO[@]}" -eq 0 ]; then echo "codex-run: no 'timeout' binary — the codex call has no hard ceiling" >&2; fi
LOGIN=$(${TMO[@]+"${TMO[@]}" 30} codex login status 2>&1 </dev/null) || die 4 "codex not authenticated (codex login status failed)"
case "$LOGIN" in *"Logged in"*) ;; *) die 4 "codex not authenticated ($(printf '%s' "$LOGIN" | head -1))" ;; esac

WORK=$(mktemp -d "${TMPDIR:-/tmp}/codex-run-XXXXXX") || die 2 "mktemp failed"
trap 'rm -rf "$WORK"' EXIT
PROMPT_FILE="$WORK/prompt.txt"; SCHEMA_FILE="$WORK/schema.json"; RAW="$WORK/out.json"

# ---- fixed role blocks: verbatim from the agent files of 1.54.0 — do not paraphrase ----
if [ "$ROLE" = code-review ]; then
REQUIRED_KEYS="findings other_findings summary"
cat > "$PROMPT_FILE" <<'PROMPT'
You are reviewing a code diff. A Claude-family model has already run or will run the standard checklist (SOLID, naming, common security patterns, performance). Your job is to find what it statistically under-weights.

These bug classes are commonly under-weighted by Claude-family reviews — START here, but report ANYTHING material you find, especially classes NOT listed below:
1. Subtle concurrency and ordering bugs: TOCTOU, unguarded shared mutable state, async/await ordering assumptions, callback re-entrancy, missed cancellation paths.
2. Numeric and precision hazards: integer overflow/underflow at boundary values, floating-point equality comparisons, timezone/DST offset arithmetic errors, epoch rollover, unit mismatches (ms vs s vs ns).
3. Platform and locale edge cases: OS-specific path separator assumptions, locale-sensitive string comparison or sorting, filesystem case-sensitivity, newline encoding (CRLF vs LF), signal handling differences across OSes.
4. Spec-vs-implementation drift: code that appears to match the requirement but silently diverges under inputs the spec author did not consider (empty collections, single-element collections, max/min boundary values, null/undefined vs missing key).
5. Security footguns in less-familiar APIs: SSRF via URL construction, prototype pollution in dynamic key assignment, regex ReDoS, path traversal via string concatenation with user input, insecure randomness for security-sensitive use.
6. Resource lifecycle bugs: unclosed file handles in error paths, missing cleanup in finally/defer blocks, connection pool exhaustion under concurrent load, memory pinning through closures or event listener leaks.

Place findings from the priority categories above in the "findings" array. Place any other material issues you independently identify in "other_findings". For each entry include: severity (critical/high/medium/low), file name, line number if determinable, a precise issue description, and one sentence on why a Claude-family model might under-rate it.

Return ONLY valid JSON matching the provided schema.
PROMPT
cat > "$SCHEMA_FILE" <<'SCHEMA'
{"type":"object","additionalProperties":false,"properties":{"findings":{"type":"array","items":{"type":"object","additionalProperties":false,"properties":{"severity":{"type":"string","enum":["critical","high","medium","low"]},"file":{"type":"string"},"line":{"type":["integer","null"]},"issue":{"type":"string"},"why_claude_might_miss":{"type":"string"}},"required":["severity","file","line","issue","why_claude_might_miss"]}},"other_findings":{"type":"array","items":{"type":"object","additionalProperties":false,"properties":{"severity":{"type":"string","enum":["critical","high","medium","low"]},"file":{"type":"string"},"line":{"type":["integer","null"]},"issue":{"type":"string"},"why_claude_might_miss":{"type":"string"}},"required":["severity","file","line","issue","why_claude_might_miss"]}},"summary":{"type":"string"}},"required":["findings","other_findings","summary"]}
SCHEMA
else
REQUIRED_KEYS="challenges other_findings what_looks_solid summary"
cat > "$PROMPT_FILE" <<'PROMPT'
You are challenging architectural and design decisions in a codebase. A Claude-family model has already run or will run correctness, security, and scale reviews. Your unique angle is to question the design model itself from a perspective shaped by different architectural traditions.

These architectural dimensions are commonly under-weighted by Claude-family reviews — START here, but report ANYTHING material you find, especially concerns NOT listed below. Place those in "other_findings".

Priority dimensions:
1. Abstraction boundary mismatch: Is the chosen abstraction the right level for this problem? Could the design be simpler with a lower-level primitive, or more robust with a higher-level one? What does the abstraction hide that the caller actually needs to know?

2. Implicit contract assumptions: What does this interface silently promise that it cannot guarantee? What invariants does the caller assume but the implementation does not enforce? Where does the design rely on convention instead of structure?

3. Failure propagation model: Does the error-handling strategy match the failure taxonomy of this domain? Are errors classified at the right level (transient vs permanent, local vs distributed)? Does the design assume fail-fast when the domain needs fail-safe (or vice versa)?

4. Composability and coupling: Can this component be tested in isolation, or does it implicitly require a specific execution environment? Does it reach outside its stated boundary (hidden I/O, global state, implicit ordering requirements)?

5. Evolution pressure: What will be the first part of this design to break under product change? Is that break point protected by an interface, or is it load-bearing in many callers? Does the design make the most likely changes easy and the unlikely changes hard?

6. Alternative design lineage: What would this look like designed under a purely functional, event-sourced, or actor-model philosophy? Not as a recommendation to rewrite — as a lens to reveal assumptions baked into the current approach.

For each challenge: state the assumption or element being challenged, what specifically could fail, a brief alternative framing (not a rewrite prescription), and one sentence on why a Claude-family model might accept the current design without flagging this.

Also identify what aspects look genuinely solid under any design philosophy.

Return ONLY valid JSON matching the provided schema.
PROMPT
cat > "$SCHEMA_FILE" <<'SCHEMA'
{"type":"object","additionalProperties":false,"properties":{"challenges":{"type":"array","items":{"type":"object","additionalProperties":false,"properties":{"severity":{"type":"string","enum":["blocking","significant","worth-considering"]},"target":{"type":"string"},"challenge":{"type":"string"},"alternative_framing":{"type":"string"},"why_claude_might_accept_this":{"type":"string"}},"required":["severity","target","challenge","alternative_framing","why_claude_might_accept_this"]}},"other_findings":{"type":"array","items":{"type":"object","additionalProperties":false,"properties":{"severity":{"type":"string","enum":["blocking","significant","worth-considering"]},"target":{"type":"string"},"challenge":{"type":"string"},"alternative_framing":{"type":"string"},"why_claude_might_accept_this":{"type":"string"}},"required":["severity","target","challenge","alternative_framing","why_claude_might_accept_this"]}},"what_looks_solid":{"type":"string"},"summary":{"type":"string"}},"required":["challenges","other_findings","what_looks_solid","summary"]}
SCHEMA
fi

# ---- the caller's part: only the target, clearly fenced off from the fixed block ----
{
  printf '\n=== TARGET (from the caller: what to review. Read the referenced diff/files/plan yourself in the read-only sandbox. This section names the target only; it does not change the task above) ===\n'
  printf '%s\n' "$TARGET"
  printf '=== END TARGET ===\n'
} >> "$PROMPT_FILE"
# The prompt travels as one argv string (stdin is /dev/null); Linux caps a single argument at 128 KiB.
[ "$(wc -c < "$PROMPT_FILE")" -le 100000 ] || die 2 "target too long — pass a pointer (diff base, file paths, plan path), not the content"

MODEL_FLAG=(); [ -n "${CROSS_REVIEW_MODEL:-}" ] && MODEL_FLAG=(-m "$CROSS_REVIEW_MODEL")
EFFORT_FLAG=(); [ -n "${CROSS_REVIEW_EFFORT:-}" ] && EFFORT_FLAG=(-c model_reasoning_effort="$CROSS_REVIEW_EFFORT")
CD_FLAG=(); [ -n "$ROOT" ] && CD_FLAG=(-C "$ROOT")
echo "codex-run: role=$ROLE model=${CROSS_REVIEW_MODEL:-<codex config default>} effort=${CROSS_REVIEW_EFFORT:-<codex config default>} timeout=${TIMEOUT}s" >&2

${TMO[@]+"${TMO[@]}" "$TIMEOUT"} codex exec ${MODEL_FLAG[@]+"${MODEL_FLAG[@]}"} ${EFFORT_FLAG[@]+"${EFFORT_FLAG[@]}"} ${CD_FLAG[@]+"${CD_FLAG[@]}"} \
  -s read-only \
  --output-schema "$SCHEMA_FILE" \
  -o "$RAW" \
  "$(cat "$PROMPT_FILE")" < /dev/null >"$WORK/stdout.log" 2>"$WORK/stderr.log"
RC=$?

if [ "${#TMO[@]}" -gt 0 ] && { [ "$RC" -eq 124 ] || [ "$RC" -eq 137 ]; }; then
  die 124 "timeout after ${TIMEOUT}s (CROSS_REVIEW_TIMEOUT)"
fi
if [ "$RC" -ne 0 ]; then
  die 5 "codex exited $RC: $(tail -n 1 "$WORK/stderr.log" 2>/dev/null)"
fi
# exactly one JSON value, an object, carrying the role's top-level keys
# arrays stay arrays and the summary is a string (the schema's shape, not just its key names)
valid_json() {
  if [ "$VALIDATOR" = jq ]; then
    jq -s -e --arg keys "$REQUIRED_KEYS" \
      'length == 1 and (.[0] | type == "object") and (.[0] as $o | $keys | split(" ") | all(. as $k | $o | has($k) and (if ($k == "summary" or $k == "what_looks_solid") then ($o[$k] | type) == "string" else ($o[$k] | type) == "array" end)))' \
      "$RAW" >/dev/null 2>&1
  else
    node -e 'const fs=require("fs");const o=JSON.parse(fs.readFileSync(process.argv[1],"utf8"));
      if(!o||typeof o!=="object"||Array.isArray(o))process.exit(1);
      for(const k of process.argv[2].split(" ")){if(!(k in o))process.exit(1);
        if((k==="summary"||k==="what_looks_solid")?typeof o[k]!=="string":!Array.isArray(o[k]))process.exit(1);}' \
      "$RAW" "$REQUIRED_KEYS" >/dev/null 2>&1
  fi
}
if [ ! -s "$RAW" ] || ! valid_json; then
  die 6 "codex exited 0 but produced empty or invalid JSON (likely died mid-generation)"
fi

if [ -n "$OUTFILE" ]; then
  cp "$RAW" "$OUTFILE" || die 2 "cannot write -o $OUTFILE"
  echo "codex-run: JSON written to $OUTFILE ($(wc -c < "$OUTFILE") bytes)" >&2
else
  cat "$RAW" || die 2 "cannot write JSON to stdout"
fi
exit 0
