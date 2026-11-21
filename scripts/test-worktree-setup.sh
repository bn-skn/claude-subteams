#!/usr/bin/env bash
# test-worktree-setup.sh — тесты scripts/worktree-setup.sh (1.51.0): зеркало вложенных
# node_modules, workspace-ссылки внутрь worktree, пропуск vendor/ и node_modules внутри
# node_modules, неприкосновенность главного чекаута, идемпотентность, проектный хук
# .worktree-setup. Всё живёт во временном каталоге в $TMPDIR и удаляется на выходе;
# глобальный git-конфиг не читается.
# Использование: bash scripts/test-worktree-setup.sh   (exit 0 = все PASS, иначе 1)
set -u

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WS="$DIR/scripts/worktree-setup.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-wt-setup-XXXXXX")
TMP=$(cd -P "$TMP" && pwd)
trap 'rm -rf "$TMP"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
unset GIT_INDEX_FILE GIT_DIR GIT_WORK_TREE

FAILS=0; PASSES=0
check() { # <name> <expected> <actual>
  if [ "$2" = "$3" ]; then echo "PASS $1"; PASSES=$((PASSES+1)); else echo "FAIL $1: expected [$2] got [$3]"; [ -n "${ERR:-}" ] && printf "     last stderr: %s\n" "$(printf "%s" "$ERR" | tail -2)"; FAILS=$((FAILS+1)); fi
}
RC=0; OUT=""; ERR=""
ws() { # <args...> -> RC OUT ERR
  bash "$WS" "$@" >"$TMP/out" 2>"$TMP/err"; RC=$?; OUT=$(cat "$TMP/out"); ERR=$(cat "$TMP/err")
}
# Everything under <dir>: path, type, link target, content hash — a byte-level fingerprint.
fingerprint() {
  (cd "$1" && find . -path ./.git -prune -o -print | LC_ALL=C sort | while IFS= read -r p; do
     if [ -L "$p" ]; then echo "L $p -> $(readlink "$p")"
     elif [ -d "$p" ]; then echo "D $p"
     else echo "F $p $(cksum < "$p")"; fi
   done)
}
tgt() { readlink "$1" 2>/dev/null || echo "<not a link>"; }

# ---- fixture: main checkout of a multi-package repo ----
M="$TMP/main repo"   # a space in the path on purpose
mkdir -p "$M" && git -C "$M" init -q -b main
mkdir -p "$M/shared/src" "$M/app" "$M/vendor/lib" "$M/untracked-pkg"
echo '{"name":"root"}'   > "$M/package.json"
echo '{"name":"shared"}' > "$M/shared/package.json"
echo '{"name":"app"}'    > "$M/app/package.json"
echo '{"name":"vlib"}'   > "$M/vendor/lib/package.json"
echo 'export const x = 1' > "$M/shared/src/index.ts"
printf 'node_modules/\ndist/\n/untracked-pkg/\n' > "$M/.gitignore"
git -C "$M" add -A && git -C "$M" commit -q -m init
# root node_modules: a package, a relative workspace link, a scoped workspace link, a
# scoped plain package, write targets that must NOT be shared, and an inner node_modules.
mkdir -p "$M/node_modules/leftpad" "$M/node_modules/@scope/plain" "$M/node_modules/.vite" \
         "$M/node_modules/.bin" "$M/node_modules/leftpad/node_modules/inner"
echo 'module.exports=1' > "$M/node_modules/leftpad/index.js"
ln -s ../shared "$M/node_modules/shared"
ln -s ../../shared "$M/node_modules/@scope/shared"
echo '{}' > "$M/node_modules/.package-lock.json"
# nested: app/node_modules with a relative workspace link
mkdir -p "$M/app/node_modules/dep"
ln -s ../../shared "$M/app/node_modules/shared"
# must be skipped: vendor/, an untracked package dir, node_modules inside node_modules
mkdir -p "$M/vendor/lib/node_modules/v" "$M/untracked-pkg/node_modules/u"
echo '{"name":"u"}' > "$M/untracked-pkg/package.json"
BEFORE=$(fingerprint "$M")

W="$TMP/wt1"
git -C "$M" worktree add -q --detach "$W" HEAD
ws "$W"
check "setup on a fresh worktree exits 0" 0 "$RC"
check "root node_modules is a real directory (mirror), not a symlink" "dir" "$( [ -d "$W/node_modules" ] && [ ! -L "$W/node_modules" ] && echo dir)"
check "root workspace link copied verbatim (relative)" "../shared" "$(tgt "$W/node_modules/shared")"
check "root workspace link resolves INSIDE the worktree" "$W/shared" "$(cd -P "$W/node_modules/shared" && pwd)"
check "scoped workspace link resolves inside the worktree" "$W/shared" "$(cd -P "$W/node_modules/@scope/shared" && pwd)"
check "plain package links to the main checkout (absolute)" "$M/node_modules/leftpad" "$(tgt "$W/node_modules/leftpad")"
check "scoped plain package links to the main checkout" "$M/node_modules/@scope/plain" "$(tgt "$W/node_modules/@scope/plain")"
check ".bin is shared" "$M/node_modules/.bin" "$(tgt "$W/node_modules/.bin")"
check ".vite (a tool write target) is NOT shared" "absent" "$( [ -e "$W/node_modules/.vite" ] || [ -L "$W/node_modules/.vite" ] || echo absent)"
check ".package-lock.json is NOT shared" "absent" "$( [ -e "$W/node_modules/.package-lock.json" ] || echo absent)"
check "nested app/node_modules mirrored, its workspace link resolves inside the worktree" "$W/shared" "$(cd -P "$W/app/node_modules/shared" && pwd)"
check "nested app/node_modules plain dep links to main" "$M/app/node_modules/dep" "$(tgt "$W/app/node_modules/dep")"
check "vendor/ node_modules skipped" "absent" "$( [ -e "$W/vendor/lib/node_modules" ] || echo absent)"
check "node_modules inside node_modules not set up separately" "0" "$(printf '%s' "$OUT" | grep -c 'leftpad/node_modules')"
check "untracked package dir skipped" "0" "$(printf '%s' "$OUT" | grep -c 'untracked-pkg')"
check "main checkout byte-identical after setup" "$BEFORE" "$(fingerprint "$M")"

# writing through the worktree's mirror must not reach the main checkout
mkdir -p "$W/node_modules/.vite/vitest" && echo r > "$W/node_modules/.vite/vitest/results.json"
check "a tool cache written in the worktree stays out of main" "$BEFORE" "$(fingerprint "$M")"
rm -rf "$W/node_modules/.vite"

SNAP=$(fingerprint "$W")
ws "$W"
check "re-run exits 0" 0 "$RC"
check "re-run is a no-op on the worktree" "$SNAP" "$(fingerprint "$W")"
mkdir -p "$M/node_modules/newpkg"
ws "$W"
check "re-run picks up a package the main checkout gained" "$M/node_modules/newpkg" "$(tgt "$W/node_modules/newpkg")"
rm -rf "$M/node_modules/newpkg"
mkdir -p "$M/node_modules/@scope/newscoped"
ws "$W"
check "re-run picks up a SCOPED package the main checkout gained" "$M/node_modules/@scope/newscoped" "$(tgt "$W/node_modules/@scope/newscoped")"
rm -rf "$M/node_modules/@scope/newscoped"

# ---- depth bound ----
W6="$TMP/wt6"
git -C "$M" worktree add -q --detach "$W6" HEAD
WORKTREE_SETUP_NM_DEPTH=1 ws "$W6"
check "WORKTREE_SETUP_NM_DEPTH=1: nested app/node_modules not set up" "absent:dir" "$( [ -e "$W6/app/node_modules" ] || echo absent):$( [ -d "$W6/node_modules" ] && echo dir)"

# ---- a node_modules that is itself a symlink in main (project-managed) ----
W2="$TMP/wt2"
ln -s ../node_modules "$M/shared/node_modules"
git -C "$M" worktree add -q --detach "$W2" HEAD
ws "$W2"
check "project-managed node_modules symlink recreated verbatim" "../node_modules" "$(tgt "$W2/shared/node_modules")"
rm "$M/shared/node_modules"

# ---- worktree set up by an older version: whole-directory symlink is left, with a warning ----
W3="$TMP/wt3"
git -C "$M" worktree add -q --detach "$W3" HEAD
ln -s "$M/node_modules" "$W3/node_modules"
ws "$W3"
check "old whole-directory symlink left in place" "$M/node_modules" "$(tgt "$W3/node_modules")"
check "old whole-directory symlink with workspace links warns" "1" "$(printf '%s' "$ERR" | grep -c 'resolve to the MAIN checkout')"

# ---- a real node_modules the user made is untouched ----
W4="$TMP/wt4"
git -C "$M" worktree add -q --detach "$W4" HEAD
mkdir -p "$W4/node_modules/own"
ws "$W4"
check "user's own real node_modules untouched" "own" "$(ls -A "$W4/node_modules")"

# ---- project hook .worktree-setup ----
W5="$TMP/wt5"
git -C "$M" worktree add -q --detach "$W5" HEAD
printf '#!/bin/bash\nset -e\nmkdir -p shared/dist\necho "$PWD|$WORKTREE_SETUP_MAIN|$WORKTREE_SETUP_TARGET" > shared/dist/built\n' > "$W5/.worktree-setup"
chmod +x "$W5/.worktree-setup"
ws "$W5"
check "hook: setup exits 0" 0 "$RC"
check "hook ran in the worktree root with MAIN/TARGET env" "$W5|$M|$W5" "$(cat "$W5/shared/dist/built" 2>/dev/null)"
check "hook output stays in the worktree" "absent" "$( [ -e "$M/shared/dist" ] || echo absent)"
printf '#!/bin/bash\nexit 7\n' > "$W5/.worktree-setup"
ws "$W5"
check "failing hook fails setup with exit 3" 3 "$RC"
check "failing hook is named with its exit code" "1" "$(printf '%s' "$ERR" | grep -c 'failed (exit 7)')"
chmod -x "$W5/.worktree-setup"
ws "$W5"
check "non-executable hook fails setup with exit 3" 3 "$RC"

# ---- package dir missing in the worktree's commit / symlinked out of it (separate repo) ----
M2="$TMP/repo2"; mkdir -p "$M2" && git -C "$M2" init -q -b main
echo '{}' > "$M2/package.json"; git -C "$M2" add -A && git -C "$M2" commit -q -m c1
git -C "$M2" worktree add -q --detach "$TMP/wt-old" HEAD            # commit WITHOUT pkgs
mkdir -p "$M2/gone" "$M2/esc"; echo '{}' > "$M2/gone/package.json"; echo '{}' > "$M2/esc/package.json"
git -C "$M2" add -A && git -C "$M2" commit -q -m c2
git -C "$M2" worktree add -q -b symbr "$TMP/wt-sym" HEAD
rm -rf "$TMP/wt-sym/esc"; ln -s "$M2/esc" "$TMP/wt-sym/esc"         # branch symlinks esc/ into main
ln -s ../shared-x "$M2/gone/node_modules"; mkdir -p "$M2/esc/node_modules/dep"   # gone/: project-managed link
M2_BEFORE=$(fingerprint "$M2")
ws "$TMP/wt-old"
check "missing package dir + main symlinked node_modules: exit 0 (not 3)" 0 "$RC"
check "missing package dir: nothing created in the worktree" "absent" "$( [ -e "$TMP/wt-old/gone" ] || [ -L "$TMP/wt-old/gone" ] || echo absent)"
ws "$TMP/wt-sym"
check "package dir symlinked into main: exit 0" 0 "$RC"
check "package dir symlinked into main: warns and skips" "1" "$(printf '%s' "$ERR" | grep -c 'resolves outside this worktree')"
check "package dir symlinked into main: main untouched" "$M2_BEFORE" "$(fingerprint "$M2")"

# ---- safety properties kept ----
ws "$M"
check "main checkout refused (exit 2)" 2 "$RC"
check "main checkout still byte-identical at the end" "$BEFORE" "$(fingerprint "$M")"

echo
if [ "$FAILS" -eq 0 ]; then echo "ALL PASS ($PASSES)"; else echo "$FAILS FAILED ($PASSES passed)"; fi
[ "$FAILS" -eq 0 ]
