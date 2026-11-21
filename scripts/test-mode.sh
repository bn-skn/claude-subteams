#!/bin/bash
# test-mode.sh — lib-mode.sh matrix + "no literal flag comparison left" guard (1.51.0, plan R1).
# Standalone: sandbox in mktemp -d, no network, no writes outside it.
DIR="$(cd "$(dirname "$0")/.." && pwd)"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE CLAUDE_SUBTEAMS_MULTI_INSTANCE
S=$(mktemp -d) || exit 1
trap 'rm -rf "$S"' EXIT
PASS=0; FAIL=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "FAIL: $1 (want '$2', got '$3')"; fi
}

# ---- fixtures ----
git init -q "$S/normal" && git -C "$S/normal" commit -q --allow-empty -m init
git init -q "$S/unborn"
git init -q --bare "$S/bare.git"
mkdir "$S/plain"
mkdir -p "$S/normal/.git/hooks"   # inside the .git dir: --is-inside-work-tree prints false, rc 0

# ---- matrix: flag × repo kind → mode ----
. "$DIR/scripts/lib-mode.sh"
mode() { CLAUDE_SUBTEAMS_MULTI_INSTANCE="$1" mi_mode "$2" 2>/dev/null; }
for flag in "" 0 off 1 claims junk; do
  case "$flag" in
    ""|0|off|junk) e_normal=off;     e_unborn=off;    e_bare=off;    e_plain=off ;;
    1)             e_normal=worktree; e_unborn=claims; e_bare=off;    e_plain=off ;;
    claims)        e_normal=claims;  e_unborn=claims; e_bare=off;    e_plain=off ;;
  esac
  check "flag='$flag' normal" "$e_normal" "$(mode "$flag" "$S/normal")"
  check "flag='$flag' unborn" "$e_unborn" "$(mode "$flag" "$S/unborn")"
  check "flag='$flag' bare"   "$e_bare"   "$(mode "$flag" "$S/bare.git")"
  check "flag='$flag' plain"  "$e_plain"  "$(mode "$flag" "$S/plain")"
  check "flag='$flag' inside .git dir" off "$(mode "$flag" "$S/normal/.git/hooks")"
done
# stdout carries only the mode; junk warns on stderr
check "junk warns on stderr" 1 "$(CLAUDE_SUBTEAMS_MULTI_INSTANCE=junk mi_mode "$S/normal" 2>&1 >/dev/null | grep -c 'not a known value')"
check "junk stdout is just off" off "$(CLAUDE_SUBTEAMS_MULTI_INSTANCE=junk mi_mode "$S/normal" 2>/dev/null)"
CLAUDE_SUBTEAMS_MULTI_INSTANCE=junk mi_flag_unknown; check "mi_flag_unknown junk" 0 $?
CLAUDE_SUBTEAMS_MULTI_INSTANCE=1 mi_flag_unknown; check "mi_flag_unknown known" 1 $?
CLAUDE_SUBTEAMS_MULTI_INSTANCE=1 mi_on "$S/normal"; check "mi_on worktree" 0 $?
CLAUDE_SUBTEAMS_MULTI_INSTANCE=0 mi_on "$S/normal"; check "mi_on off" 1 $?

# ---- guard: no literal flag comparison outside lib-mode.sh ----
# A comparison = the variable followed by = / == / != then whitespace (quoted or not).
# Lines whose first non-blank char is # are comments. Test files and lib-mode.sh are exempt.
LIT_RE='CLAUDE_SUBTEAMS_MULTI_INSTANCE[^}[:space:]]*\}?"?[[:space:]]*!?==?[[:space:]]'
scan() { # root → matching lines (empty = clean)
  grep -rnE "$LIT_RE" "$1/hooks" "$1/scripts" "$1/bin" 2>/dev/null \
    | grep -v -E '/(lib-mode\.sh|test-[^/]*):' \
    | grep -v -E '^[^:]+:[0-9]+:[[:space:]]*#'
}
LEFT=$(scan "$DIR")
check "no literal MULTI_INSTANCE comparison left" "" "$LEFT"
[ -z "$LEFT" ] || printf '%s\n' "$LEFT"

# Negative control: the scan must catch every literal form when one is re-inserted.
mkdir -p "$S/copy"
cp -r "$DIR/hooks" "$DIR/scripts" "$S/copy/"; [ -d "$DIR/bin" ] && cp -r "$DIR/bin" "$S/copy/"
check "control: copy is clean first" "" "$(scan "$S/copy")"
i=0
for lit in '[ "${CLAUDE_SUBTEAMS_MULTI_INSTANCE:-0}" = "1" ] || exit 0' \
           '[ "${CLAUDE_SUBTEAMS_MULTI_INSTANCE:-0}" != "1" ] && exit 0' \
           '[ "${CLAUDE_SUBTEAMS_MULTI_INSTANCE:-0}" = 1 ] && true' \
           '[ "$CLAUDE_SUBTEAMS_MULTI_INSTANCE" = 1 ] && true' \
           '[[ ${CLAUDE_SUBTEAMS_MULTI_INSTANCE:-} == 1 ]] && true'; do
  i=$((i+1))
  printf '%s\n' "$lit" >> "$S/copy/hooks/coord-notify"
  hits=$(scan "$S/copy" | grep -c .)
  check "control $i: re-inserted literal is caught" 1 "$hits"
  # drop the inserted line again
  sed -i '$d' "$S/copy/hooks/coord-notify"
done
# a commented literal and an env assignment must NOT trip the scan
printf '%s\n' '# [ "${CLAUDE_SUBTEAMS_MULTI_INSTANCE:-0}" = "1" ] in a comment' 'CLAUDE_SUBTEAMS_MULTI_INSTANCE=1 bash x' >> "$S/copy/hooks/coord-notify"
check "control: comment/env-assignment not flagged" "" "$(scan "$S/copy")"

echo "test-mode: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
