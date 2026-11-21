#!/bin/bash
# lib-mode.sh — the ONE place that decides the multi-instance mode (1.51.0, plan R1 / §11).
#
# Source it, then call:
#   mi_mode [dir]  → prints off | claims | worktree
#   mi_on   [dir]  → exit 0 when the mode is not off
#
# CLAUDE_SUBTEAMS_MULTI_INSTANCE:
#   unset / "" / 0 / off → off       (multi-instance silent, exactly as before 1.51)
#   1                    → worktree   when <dir> is inside a git WORK TREE whose HEAD
#                                     resolves and `git worktree list` works;
#                          claims     otherwise inside a work tree (unborn HEAD, worktree
#                                     list failing); off outside a work tree — outside git,
#                                     in a bare repo, or inside a .git/ directory (there
#                                     `--is-inside-work-tree` prints false with rc 0).
#   claims               → claims     inside a git work tree (the 1.50 behaviour);
#                          off elsewhere (same rule).
#   anything else        → off, with one warning on stderr. Callers drop stderr, so
#                          hooks/session-start re-surfaces it via mi_flag_unknown.
#
# Never prints anything but the mode on stdout. Never fails: any error degrades to the
# safer answer for the caller (worktree → claims → off).

mi_mode() {
  local dir="${1:-$PWD}" flag="${CLAUDE_SUBTEAMS_MULTI_INSTANCE:-}"
  case "$flag" in
    ""|0|off) printf 'off\n'; return 0 ;;
    1|claims) ;;
    *) printf '[subteams] CLAUDE_SUBTEAMS_MULTI_INSTANCE=%s is not a known value (use 1, claims, 0); treating as off\n' "$flag" >&2
       printf 'off\n'; return 0 ;;
  esac
  # Inside a git work tree at all?
  if [ "$(git -C "$dir" rev-parse --is-inside-work-tree 2>/dev/null)" != "true" ]; then
    printf 'off\n'; return 0
  fi
  if [ "$flag" = "claims" ]; then printf 'claims\n'; return 0; fi
  # flag = 1: worktree mode needs a resolvable HEAD and a working `git worktree list`.
  if ! git -C "$dir" rev-parse --verify -q HEAD >/dev/null 2>&1 \
     || ! git -C "$dir" worktree list --porcelain >/dev/null 2>&1; then
    printf 'claims\n'; return 0
  fi
  printf 'worktree\n'
}

# exit 0 when the flag is set to a value mi_mode does not know (so mode silently = off).
mi_flag_unknown() {
  case "${CLAUDE_SUBTEAMS_MULTI_INSTANCE:-}" in ""|0|off|1|claims) return 1 ;; *) return 0 ;; esac
}

mi_on() {
  [ "$(mi_mode "${1:-$PWD}" 2>/dev/null)" != "off" ]
}
