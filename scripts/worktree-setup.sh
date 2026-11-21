#!/bin/bash
# worktree-setup.sh — prepare a LINKED git worktree for development, portably.
#
# Run this once right after `git worktree add` (or `claude --worktree <name>`) creates a
# new linked worktree. It never touches the main checkout's content — it only wires the
# new worktree up to share what's safe to share (node_modules: the root one and every
# nested one next to a tracked package.json, as per-entry MIRRORS so workspace links stay
# inside the worktree), clears what must never be shared across branches (stale build
# caches), and finally runs the project's own `.worktree-setup` hook if the repo has one
# (builds gitignored artifacts the tests need). It does NOT touch .env, store/, or any
# runtime DB — that's `.worktreeinclude`'s job (gitignored secrets) and the main
# checkout's job (live state), never a linked worktree's.
#
# Usage: worktree-setup.sh [--] [<path-to-worktree>]
#   <path-to-worktree>   defaults to the current directory. Resolved to the worktree's
#                         ROOT (via `git rev-parse --show-toplevel`) even if you point it
#                         at a subdirectory — the symlink and the build-cache cleanup both
#                         need to land at the root, not wherever you happened to be
#                         standing when you ran this. Must be a LINKED worktree — running
#                         this against the main checkout is refused (see below).
#   --                    end of options; whatever follows is the path even if it starts
#                         with '-'.
#
# Non-Node ecosystems (Rust/Python/Go): this script only NAMES their manifest files if
# present (Cargo.toml, requirements.txt, pyproject.toml, go.mod) — it never installs
# anything for them. It used to (a since-removed --full-setup flag): those install
# branches ran whichever pip/poetry/cargo/go happened to be first on PATH, no venv
# guarantee, and `pip install -e .` in particular can repoint a shared Python
# environment's package at this worktree — the same class of bug this whole script exists
# to prevent for Node, just in a different ecosystem. Install these yourself; they're
# cheap and not shared across worktrees the way node_modules is, so there's no correctness
# reason to automate it here.
#
# Why this exists (Node.js specifically): a project's node_modules can be large and
# contain native addons (e.g. better-sqlite3) built against one specific Node ABI
# (`process.versions.modules`). Re-running `npm install` per worktree means N full copies
# plus N native rebuilds — for a live-service repo, `npm install` from ANYWHERE other than
# the main checkout also risks mutating the one node_modules a running process depends on.
# The fix: every worktree LINKS to the main checkout's installed packages instead of
# installing its own, and only the main checkout ever runs `npm install`/`npm ci`. Details
# (mirror vs. whole-directory symlink, what's not shared) at the Node.js section below.
#
# Environment: WORKTREE_SETUP_NM_DEPTH (default 4) bounds how deep nested node_modules are
# looked for. The project hook gets WORKTREE_SETUP_MAIN / WORKTREE_SETUP_TARGET.
#
# Exit codes: 0 success (including a no-op re-run or a non-fatal warning — this script
# reports problems loudly but does not abort on recoverable ones, so it's safe to call
# from an automated worktree-creation step); 1 usage/argument error; 2 target is not a
# linked worktree (see the main-checkout check below) or not inside a git working tree at
# all; 3 the target IS a linked worktree but setup couldn't complete — git repo state
# prevented determining the main worktree, a filesystem operation (symlink creation)
# failed, or the project's `.worktree-setup` hook is not executable or exited non-zero. 1/2 mean "you called this wrong or pointed it at the wrong directory"; 3 means
# "you called it right and it still didn't work — go read the warning above."

set -uo pipefail

# A caller with GIT_DIR/GIT_WORK_TREE/GIT_INDEX_FILE exported (left over from a git hook,
# or from other scripting earlier in the same shell) silently redirects EVERY git command
# below at whatever repo those point to — `git -C <dir>` changes cwd before git runs, it
# does NOT override an already-exported GIT_DIR. Reproduced live: with GIT_DIR exported to
# the main checkout's .git, a real linked worktree got misdiagnosed as "the main checkout"
# (wrong diagnosis, though it still refused to run — this unset makes the diagnosis
# correct, not just the refusal safe).
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

_die() { echo "[worktree-setup] $1" >&2; exit "${2:-1}"; }
_warn() { echo "[worktree-setup] WARNING: $*" >&2; }
_info() { echo "[worktree-setup] $*"; }

usage() {
  # Print the header comment above verbatim rather than a hardcoded line range: a fixed
  # `sed -n 'a,bp'` silently truncates the moment the header grows past line b (this
  # happened once already — the old range cut off before the exit-codes paragraph).
  # Print every leading comment/blank line, stop at the first real code line (`set -uo
  # pipefail`).
  awk 'NR==1{next} /^#/{sub(/^# ?/,""); print; next} /^[[:space:]]*$/{print ""; next} {exit}' "$0"
}

# Resolve symlinks/relative bits to an absolute path.
# readlink -f is GNU-specific; older macOS/BSD readlink has no -f flag at all (unlike
# `cd`+`pwd -P`, which is POSIX-portable), so on that platform a perfectly valid symlink
# would resolve to empty and get misreported below as "<broken>". Prefer readlink -f when
# it's available (it also canonicalizes a path whose final component doesn't exist, which
# cd can't do) and fall back to cd+pwd -P — the two paths compared with this function are
# both known-existing here, so the fallback is exact for our actual use.
_realpath() {  # _realpath <path>
  readlink -f -- "$1" 2>/dev/null && return 0
  ( cd -- "$1" 2>/dev/null && pwd -P )
}

# ---- Argument parsing: one optional positional path, either before or after `--`. ----
TARGET=""
TARGET_GIVEN=0
END_OF_OPTS=0
for arg in "$@"; do
  if [ "$END_OF_OPTS" -eq 0 ]; then
    case "$arg" in
      --) END_OF_OPTS=1; continue ;;
      -h|--help) usage; exit 0 ;;
      -*) _die "unknown option '$arg' (usage: worktree-setup.sh [--] [<path>])" ;;
    esac
  fi
  [ "$TARGET_GIVEN" -eq 0 ] || _die "unexpected extra argument '$arg' (only one worktree path is accepted)"
  TARGET="$arg"
  TARGET_GIVEN=1
done
if [ "$TARGET_GIVEN" -eq 1 ]; then
  # An explicitly-passed empty string ("") is a caller bug, not "no argument" — falling
  # through to $PWD here would silently set up whatever directory happened to be current
  # instead of erroring, which is worse than just rejecting it.
  [ -n "$TARGET" ] || _die "worktree path must not be empty (pass no argument at all to default to \$PWD)"
else
  TARGET="$PWD"
fi

[ -d "$TARGET" ] || _die "no such directory: $TARGET"
TARGET=$(cd "$TARGET" 2>/dev/null && pwd -P) || _die "cannot resolve '$TARGET'"

command -v git >/dev/null 2>&1 || _die "git not found on PATH"
git -C "$TARGET" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
  || _die "'$TARGET' is not inside a git working tree" 2

# Normalize to the worktree ROOT. Without this, running from a subdirectory (e.g.
# `cd <worktree>/src && worktree-setup.sh`) would symlink node_modules and sweep
# *.tsbuildinfo under src/ only — the root stays bare, tsc/vitest run from the root fail
# in a way that doesn't look like "forgot to run setup", and the build-cache cleanup
# becomes silently partial. Note: if $TARGET is an INITIALIZED submodule, --show-toplevel
# correctly resolves to the submodule's own root (it's its own repo) — that's intentional,
# not a bug, a submodule has its own package.json/node_modules if any.
TARGET=$(git -C "$TARGET" rev-parse --show-toplevel 2>/dev/null) \
  || _die "'$TARGET' is inside a git working tree but 'git rev-parse --show-toplevel' failed" 2
TARGET=$(cd "$TARGET" 2>/dev/null && pwd -P) || _die "cannot resolve worktree root '$TARGET'"

# Resolve `git rev-parse <flag>` (run with cwd=<dir>) to an ABSOLUTE, symlink-resolved
# path. The raw output can be relative to <dir> OR already absolute depending on git
# version/layout — cd'ing into it from within <dir> handles both cases uniformly, same
# trick coord.sh's _repokey uses for --git-common-dir. Do NOT string-concat <dir> with the
# raw output: that breaks the moment the output is already absolute.
_abs_git_path() {  # _abs_git_path <dir> <git-rev-parse-flag>
  local dir="$1" flag="$2" rel
  ( cd "$dir" 2>/dev/null || exit 1
    rel=$(git rev-parse "$flag" 2>/dev/null) || exit 1
    cd "$rel" 2>/dev/null || exit 1
    pwd -P
  )
}

# ---- Refuse to run against the main checkout. ----
# A linked worktree's --git-dir lives UNDER the main checkout's --git-common-dir (typically
# <common>/worktrees/<name>); the main checkout is the one case where --git-dir AND
# --git-common-dir resolve to the exact same path. This is the standard git-documented way
# to tell the two apart (see `git help worktree`), and it doesn't depend on any naming
# convention for the worktree directory itself.
GIT_DIR_ABS=$(_abs_git_path "$TARGET" --git-dir) || _die "git rev-parse --git-dir failed in '$TARGET'"
GIT_COMMON_DIR_ABS=$(_abs_git_path "$TARGET" --git-common-dir) || _die "git rev-parse --git-common-dir failed in '$TARGET'"

if [ "$GIT_DIR_ABS" = "$GIT_COMMON_DIR_ABS" ]; then
  _die "'$TARGET' is the MAIN checkout, not a linked worktree — nothing to set up here.
  This script prepares linked worktrees (created via 'git worktree add' or 'claude
  --worktree <name>') to share the main checkout's node_modules. The main checkout already
  has its own node_modules and is the ONLY place 'npm install'/'npm ci' should run." 2
fi

# ---- Find the main worktree. ----
# `git worktree list --porcelain` always lists the main worktree FIRST (git-documented
# behavior) — more robust than assuming the main worktree is literally
# dirname(git-common-dir), which happens to be true today but isn't part of git's
# documented contract the way worktree-list ordering is.
#
# Parsing it is trickier than it looks: `awk '{print $2}'` (the previous approach here)
# truncates at the first SPACE in the path. Reproduced live: main checkout at
# ".../sp2/dev repo" with a sibling ".../sp2/dev" present — awk silently returned the
# sibling, this script symlinked THAT project's node_modules, told the caller to run npm
# install there, and exited 0. That's the exact hazard this whole script exists to
# prevent, just aimed at the wrong directory.
#
# Fix: prefer `--porcelain -z` (NUL-terminated fields, git >= 2.36 — this host runs 2.53)
# piped through `tr '\0' '\n'`, which reconstructs the exact same line layout as the
# non-`-z` form but is immune to any special character in the path. If `-z` isn't
# supported, fall back to the plain form — `sed -n 's/^worktree //p'` is still correct
# there for embedded spaces/tabs (unlike awk, sed doesn't tokenize on whitespace); the one
# thing that fallback can't handle is a literal newline embedded in the path, which the
# -z form exists to cover and which worktree paths do not contain in practice.
_worktree_porcelain() {
  local out
  # IMPORTANT: convert NUL -> newline INSIDE the pipeline that feeds $(...), not after
  # capturing it. Bash command substitution reads its output through a plain string, which
  # cannot hold an embedded NUL byte — `out=$(git ... -z)` silently DROPS every NUL
  # ("ignored null byte in input") before `tr` ever runs on it, gluing every record's
  # fields together with nothing between them. Piping through `tr` first, while the data
  # is still a byte stream and not yet a shell string, avoids that entirely.
  out=$(cd "$TARGET" && git worktree list --porcelain -z 2>/dev/null | tr '\0' '\n')
  if [ -n "$out" ]; then
    printf '%s\n' "$out"
    return 0
  fi
  ( cd "$TARGET" && git worktree list --porcelain 2>/dev/null )
}

WT_LIST=$(_worktree_porcelain)
[ -n "$WT_LIST" ] || _die "could not determine the main worktree via 'git worktree list --porcelain'" 3

# The main worktree's record is the first one, up to the first blank line (the record
# separator in both the -z-reconstructed and the plain form).
FIRST_RECORD=$(printf '%s\n' "$WT_LIST" | sed -n '1,/^$/p')
MAIN_WORKTREE_RAW=$(printf '%s\n' "$FIRST_RECORD" | sed -n 's/^worktree //p' | head -1)
[ -n "$MAIN_WORKTREE_RAW" ] && [ -d "$MAIN_WORKTREE_RAW" ] \
  || _die "could not determine the main worktree via 'git worktree list --porcelain'" 3

# Normalize with the SAME cd+pwd -P trick used for $TARGET above, so the equality check
# below compares two paths resolved identically (symlinks, trailing slashes, relative vs.
# absolute all collapsed the same way) instead of porcelain's raw string against a
# shell-resolved one.
MAIN_WORKTREE=$(cd "$MAIN_WORKTREE_RAW" 2>/dev/null && pwd -P) || _die "cannot resolve main worktree path '$MAIN_WORKTREE_RAW'" 3

# A bare repository's first porcelain record has no working tree at all — it has a
# "bare" attribute line instead of HEAD/branch. It's still "the main worktree" in git's
# terms, but there is no node_modules concept there; the Node section below skips it with
# an explicit message rather than telling the caller to `npm install` inside a bare repo.
MAIN_IS_BARE=0
printf '%s\n' "$FIRST_RECORD" | grep -q '^bare$' && MAIN_IS_BARE=1

# This should only be reachable if $TARGET slipped past the linked-worktree check above —
# e.g. a stray GIT_DIR/GIT_WORK_TREE pointed git at the wrong repo (the unset near the top
# of this script closes that specific hole, but this stays as defense in depth). It is a
# real, reachable check, not dead code: it was reproduced live before the unset was added.
[ "$MAIN_WORKTREE" != "$TARGET" ] \
  || _die "resolved main worktree equals target — check for stray GIT_DIR/GIT_WORK_TREE/GIT_INDEX_FILE env vars in the calling shell" 2

_info "target worktree : $TARGET"
_info "main checkout   : $MAIN_WORKTREE"

# ==========================================================================
# Node.js: share node_modules with the main checkout, never install our own.
#
# Every package directory of the repo that has a node_modules in the main checkout gets
# one here too: the ROOT one, plus NESTED ones (webchat/, bot-shared/, satellite packages
# …) discovered next to a git-TRACKED package.json, up to $WORKTREE_SETUP_NM_DEPTH levels
# deep (default 4 — node_modules at <a>/<b>/<c>/node_modules), skipping .git,
# node_modules-inside-node_modules, vendor/ and .claude/worktrees/. A multi-package repo
# that only got its root linked fails in the worktree on every test that imports a nested
# package's dependencies — measured on a real repo: 8 test files red, green in the main
# checkout.
#
# How it's shared: a MIRROR — a real directory in the worktree holding one symlink per
# entry of the main checkout's node_modules — not a symlink of the whole directory.
#   - Relative entries are workspace/`file:` links (`bot-shared -> ../../bot-shared`). A
#     whole-directory symlink makes them resolve through the MAIN checkout's real path, so
#     the worktree silently loads the main checkout's copy of its own workspace package
#     (and vi.mock of the worktree's path never matches — measured). The mirror copies
#     them VERBATIM, so they resolve inside this worktree. Such a package's gitignored
#     build output (dist/) then has to exist in the worktree — see the project hook below.
#   - Every other entry points at the main checkout's absolute path (@scope directories
#     are mirrored one level down, for scoped workspace links).
#   - Dot-entries are NOT mirrored, except .bin and .pnpm (pnpm's store, which its
#     top-level links point into): they're where tools WRITE (vite's .vite-temp/.vite on
#     every build, .cache, npm's .package-lock.json), and a link would carry that write
#     into the main checkout. In the worktree they get created fresh, privately.
#   A mirror carries a marker file ($MIRROR_MARK); a re-run adds entries the main
#   checkout gained since and never overwrites or removes anything. A worktree set up by
#   an older version of this script (whole-directory symlink) is left as is, with a
#   warning if that directory holds workspace links.
# A node_modules that is itself a symlink in the main checkout (e.g. a tracked
# `pkg/node_modules -> ../node_modules`) is project-managed: recreated verbatim if the
# worktree lacks it, otherwise left alone.
# ==========================================================================

MIRROR_MARK=".worktree-setup-mirror"
NM_DEPTH="${WORKTREE_SETUP_NM_DEPTH:-4}"
case "$NM_DEPTH" in ''|*[!0-9]*) _die "WORKTREE_SETUP_NM_DEPTH must be a non-negative integer, got '$NM_DEPTH'" ;; esac
NM_LINKED=0

# ABI guard: process.versions.modules resolved AS IF you were sitting in each directory —
# a worktree may pin its own Node version via .nvmrc, so "which node runs here" can
# legitimately differ from the main checkout even though both use nvm. Sharing
# node_modules across a version mismatch would load native addons (better-sqlite3) built
# for the wrong ABI and fail at require()-time, not at setup-time — much worse to debug.
#
# Prints two lines: the ABI (or empty if it couldn't be determined), then the nvm-use
# status (ok|failed|na). "failed" specifically means a `.nvmrc` was present and `nvm use`
# could not switch to it — a KNOWN pinned-version mismatch, not a guessed one — and is
# handled separately below from "ABI just couldn't be determined at all".
_node_abi() {  # _node_abi <dir>
  (
    cd "$1" 2>/dev/null || { echo ""; echo "na"; exit 1; }
    local nvm_status="na"
    if [ -f .nvmrc ]; then
      local nvmdir="${NVM_DIR:-$HOME/.nvm}"
      if [ -s "$nvmdir/nvm.sh" ]; then
        # shellcheck disable=SC1091
        . "$nvmdir/nvm.sh" --no-use >/dev/null 2>&1
        if nvm use "$(cat .nvmrc)" >/dev/null 2>&1; then
          nvm_status="ok"
        else
          nvm_status="failed"
        fi
      fi
    fi
    local abi=""
    command -v node >/dev/null 2>&1 && abi=$(node -e 'console.log(process.versions.modules)' 2>/dev/null)
    echo "$abi"
    echo "$nvm_status"
  )
}

# Does node_modules <dir> hold workspace links — RELATIVE symlinks among its top-level
# entries or inside an @scope directory? (.bin is excluded: its relative links point at
# sibling packages inside node_modules, which resolve correctly either way.)
_has_relative_links() {  # _has_relative_links <dir>
  find "$1" -mindepth 1 -maxdepth 2 \( -path "$1/*/*" ! -path "$1/@*/*" \) -prune \
    -o -type l -lname '[!/]*' -print -quit 2>/dev/null | grep -q .
}

# Fill real directory <dst> with one symlink per entry of <src> (see header). Never
# overwrites an existing entry. Prints the number of verbatim relative links it created.
_mirror_entries() {  # _mirror_entries <src-dir> <dst-dir>
  local src="$1" dst="$2" e name lt n=0 sub abs=()
  while IFS= read -r -d '' e; do
    name=${e##*/}
    case "$name" in .bin|.pnpm) ;; .*) continue ;; esac
    if [ -e "$dst/$name" ] || [ -L "$dst/$name" ]; then
      # An @scope directory this script made earlier: descend, so a re-run still links the
      # scoped packages the main checkout gained since. Anything else: never overwrite.
      if [ "${name#@}" != "$name" ] && [ -d "$dst/$name" ] && [ ! -L "$dst/$name" ] \
         && [ ! -L "$e" ] && [ -d "$e" ]; then
        sub=$(_mirror_entries "$e" "$dst/$name") || return 1
        n=$((n + sub))
      fi
      continue
    fi
    if [ -L "$e" ] && lt=$(readlink -- "$e") && [ "${lt#/}" = "$lt" ]; then
      ln -s -- "$lt" "$dst/$name" || return 1
      n=$((n + 1))
      [ -e "$dst/$name" ] || _warn "${dst#"$TARGET"/}/$name -> $lt does not resolve in this worktree (the package is missing on this branch?)"
    elif [ ! -L "$e" ] && [ -d "$e" ] && [ "${name#@}" != "$name" ]; then
      mkdir -- "$dst/$name" || return 1
      sub=$(_mirror_entries "$e" "$dst/$name") || return 1
      n=$((n + sub))
    else
      abs+=("$e")   # linked in one batch below: one ln per entry costs seconds on a big tree
    fi
  done < <(find "$src" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)
  if [ "${#abs[@]}" -gt 0 ]; then ln -s -- "${abs[@]}" "$dst/" || return 1; fi
  echo "$n"
}

# Share one package directory's node_modules. <rel> is relative to the repo root, "" = root.
_setup_node_modules() {  # _setup_node_modules <rel>
  local rel="$1" main_pkg target_pkg main_nm target_nm label lt n
  main_pkg="$MAIN_WORKTREE${rel:+/$rel}"
  target_pkg="$TARGET${rel:+/$rel}"
  main_nm="$main_pkg/node_modules"
  target_nm="$target_pkg/node_modules"
  label="${rel:+$rel/}node_modules"

  # The package dir must exist in THIS worktree (the branch may lack it) and really live
  # inside it (a branch can symlink a package dir into main): else nothing to do here.
  if [ -n "$rel" ]; then
    [ -d "$target_pkg" ] || { _info "$label: '$rel' does not exist in this worktree — skipping."; return 0; }
    local real_pkg real_root
    real_pkg=$(cd -P "$target_pkg" 2>/dev/null && pwd -P) || return 0
    real_root=$(cd -P "$TARGET" 2>/dev/null && pwd -P) || return 0
    case "$real_pkg/" in "$real_root"/*) ;; *) _warn "$label: '$rel' resolves outside this worktree ($real_pkg) — skipping."; return 0 ;; esac
  fi

  if [ -L "$main_nm" ]; then
    if [ -e "$target_nm" ] || [ -L "$target_nm" ]; then
      _info "$label: project-managed symlink, already present — nothing to do."
    else
      lt=$(readlink -- "$main_nm") || { _warn "$label: cannot read the main checkout's symlink — skipping."; return 0; }
      ln -s -- "$lt" "$target_nm" || _die "failed to symlink '$target_nm' -> '$lt'" 3
      _info "$label: recreated the main checkout's symlink -> $lt"
    fi
    return 0
  fi
  [ -d "$target_pkg" ] || { _info "$label: '$rel' does not exist in this worktree — skipping."; return 0; }

  # ABI guard: process.versions.modules resolved AS IF you were sitting in each package
  # directory (a .nvmrc there wins).
  local main_info main_abi main_nvm target_info target_abi target_nvm block=0
  main_info=$(_node_abi "$main_pkg")
  main_abi=$(printf '%s\n' "$main_info" | sed -n 1p)
  main_nvm=$(printf '%s\n' "$main_info" | sed -n 2p)
  target_info=$(_node_abi "$target_pkg")
  target_abi=$(printf '%s\n' "$target_info" | sed -n 1p)
  target_nvm=$(printf '%s\n' "$target_info" | sed -n 2p)

  if [ "$main_nvm" = "failed" ] || [ "$target_nvm" = "failed" ]; then
    # A `.nvmrc` requested a version `nvm use` couldn't switch to (not installed). Letting
    # this fall through silently (the old `|| true`) meant BOTH sides fell back to
    # whatever `node` happened to already be active, so they'd often report the SAME ABI
    # and the mismatch guard below would never fire — a no-op in exactly the scenario it
    # exists to catch. Treat it as a known mismatch on its own, before comparing ABIs.
    block=1
    _warn "$label: a .nvmrc pins a Node version that 'nvm use' could not switch to (main checkout: \
$main_nvm, this worktree: $target_nvm) — a KNOWN pinned-version mismatch, \
not a guess. Refusing to share node_modules: run 'nvm install <version-in-.nvmrc>' \
first, or 'npm ci' inside this worktree's package directory to get its own isolated, \
correctly-built node_modules."
  elif [ -n "$main_abi" ] && [ -n "$target_abi" ] && [ "$main_abi" != "$target_abi" ]; then
    block=1
    _warn "$label: Node ABI mismatch: this worktree resolves to process.versions.modules=$target_abi, \
the main checkout resolves to $main_abi. The shared node_modules contains native addons \
(e.g. better-sqlite3) built for the main checkout's ABI — they will NOT load under a \
different one. Do NOT share it, and do NOT 'npm rebuild' the SHARED node_modules (that \
would break it for the main checkout / the live service). Instead run 'npm ci' inside \
THIS worktree to get its own isolated, correctly-built node_modules."
  elif [ -z "$main_abi" ] || [ -z "$target_abi" ]; then
    # Could not resolve an ABI on one or both sides for a reason OTHER than a failed
    # .nvmrc switch (no node on PATH at all, no nvm installed, etc). Warn but don't
    # block: if there's no working Node here, there's nothing that could load a
    # mismatched native addon in the first place, so refusing to link would only get in
    # the way with no safety benefit.
    _warn "$label: could not determine Node ABI for comparison (main checkout: '${main_abi:-<unresolved>}', \
this worktree: '${target_abi:-<unresolved>}') — no working 'node' on PATH, or nvm not \
installed. Sharing node_modules anyway; double-check manually once Node is set up here."
  fi

  if [ -L "$target_nm" ]; then
    local link_target main_nm_real
    link_target=$(_realpath "$target_nm")
    main_nm_real=$(_realpath "$main_nm")
    if [ -n "$link_target" ] && [ "$link_target" = "$main_nm_real" ]; then
      if _has_relative_links "$main_nm"; then
        _warn "$label: symlinked to the main checkout's whole directory, which holds workspace \
links — they resolve to the MAIN checkout's packages, not this worktree's. To fix: \
rm '$target_nm' and re-run this script (it will build a mirror instead)."
      else
        _info "$label: already symlinked to the main checkout — nothing to do."
      fi
    else
      _warn "$label is a symlink but points to '${link_target:-<broken>}', not the \
main checkout's node_modules ('$main_nm_real'). Leaving it alone — remove it yourself if \
this is stale."
    fi
  elif [ -d "$target_nm" ] && [ -f "$target_nm/$MIRROR_MARK" ]; then
    _mirror_entries "$main_nm" "$target_nm" >/dev/null \
      || _die "failed to refresh the mirror '$target_nm'" 3
    _info "$label: mirror already present — added any entries the main checkout gained."
  elif [ -e "$target_nm" ]; then
    _warn "$label already exists in this worktree as a real directory (not a \
symlink or a mirror made by this script) — leaving it untouched. If you want the shared \
one instead, remove it manually first: rm -rf '$target_nm'"
  elif [ "$block" -eq 1 ]; then
    _info "$label: NOT shared (see warning above) — set up this worktree's own copy instead."
  else
    mkdir -- "$target_nm" || _die "failed to create '$target_nm'" 3
    printf '%s\n' "$main_nm" > "$target_nm/$MIRROR_MARK" || _die "failed to write '$target_nm/$MIRROR_MARK'" 3
    n=$(_mirror_entries "$main_nm" "$target_nm") || _die "failed to mirror '$main_nm' into '$target_nm'" 3
    _info "$label: mirrored from $main_nm ($n workspace link(s) resolve inside this worktree)"
    NM_LINKED=1
  fi
}

# Nested package directories that have a node_modules in the main checkout, one relative
# path per NUL-terminated record. Only a git-TRACKED package.json qualifies: that keeps out
# untracked side projects, nested repos and other worktrees living under the main checkout.
_discover_nested() {
  local nm rel
  while IFS= read -r -d '' nm; do
    rel=${nm#"$MAIN_WORKTREE"/}
    rel=${rel%/node_modules}
    [ "$rel" != "node_modules" ] || continue
    git -C "$MAIN_WORKTREE" ls-files --error-unmatch -- "$rel/package.json" >/dev/null 2>&1 || continue
    printf '%s\0' "$rel"
  done < <(find "$MAIN_WORKTREE" -mindepth 1 -maxdepth "$NM_DEPTH" \
             \( -name .git -o -name vendor -o -path "$MAIN_WORKTREE/.claude/worktrees" \) -prune \
             -o -name node_modules \( -type d -o -type l \) -prune -print0 2>/dev/null | sort -z)
}

if [ "$MAIN_IS_BARE" -eq 1 ]; then
  _info "main checkout is a BARE repository (no working tree) — no node_modules concept there. Skipping Node setup."
else
  if [ -e "$MAIN_WORKTREE/node_modules" ]; then
    _setup_node_modules ""
  else
    _info "node_modules: main checkout has none at the root."
  fi
  while IFS= read -r -d '' rel; do
    _setup_node_modules "$rel"
  done < <(_discover_nested)
  if [ "$NM_LINKED" -eq 1 ]; then
    _warn "npm install/npm ci run from THIS worktree would mutate the SHARED node_modules \
that the main checkout (and any live service running from it) depends on. Only run \
'npm install'/'npm ci' from the main checkout: $MAIN_WORKTREE"
  fi
fi

# ==========================================================================
# Build cache: *.tsbuildinfo is keyed to the source tree it was built from and goes stale
# the instant the branch differs — a worktree on its own branch that inherited one (e.g.
# copied instead of freshly checked out) would make tsc silently trust a wrong incremental
# state.
#
# node_modules and .git are PRUNED (not just filtered out of the results): once
# node_modules stops being a symlink (the ABI-mismatch path above tells the caller to run
# `npm ci` inside the worktree instead) a plain path filter would still walk its full
# ~960MB / hundreds of thousands of inodes on every single future run for no reason.
# `-prune` stops the descent instead of just hiding matches after the fact.
# ==========================================================================
STALE_CACHE=$(find "$TARGET" \( -name node_modules -o -name .git \) -prune -o -name '*.tsbuildinfo' -print 2>/dev/null)
if [ -n "$STALE_CACHE" ]; then
  REMOVED=""
  while IFS= read -r f; do
    if rm -f -- "$f" 2>/dev/null; then
      REMOVED="${REMOVED}${f}"$'\n'
    else
      # Reproduced live with a DIRECTORY named "*.tsbuildinfo": `rm -f` (no -r) fails on
      # it, writes to stderr, and — before this fix — got listed as "removed" anyway
      # because the report below was generated from the find output, not from what `rm`
      # actually did. Not using -r here on purpose: a directory matching this glob is
      # unexpected enough that silently recursing into it is a worse default than warning
      # and leaving it for a human to look at.
      _warn "could not remove stale build cache '$f' (directory instead of a file? permissions?) — leaving it, tsc may trust stale state."
    fi
  done < <(printf '%s\n' "$STALE_CACHE")
  if [ -n "$REMOVED" ]; then
    _info "removed stale build cache:"
    printf '%s' "$REMOVED" | sed 's/^/  - /'
  else
    _info "build cache: found candidates but none could be removed (see warnings above)."
  fi
else
  _info "build cache: no inherited *.tsbuildinfo found."
fi

# ==========================================================================
# Other ecosystems: informative only, nothing is installed here. There used to be a
# --full-setup flag that also ran cargo build / pip install / poetry install / go mod
# download. It was removed: with both requirements.txt and pyproject.toml present it ran
# `pip install -r` AND `poetry install` back to back into whatever interpreter happened to
# be first on PATH (no venv guarantee either way), and `pip install -e .` in particular can
# repoint a shared Python environment's package at this worktree — the same class of bug
# this whole script exists to prevent for Node, just in a different ecosystem. Unlike
# node_modules, these deps are cheap and NOT shared across worktrees, so there's no
# correctness reason to automate installing them here — do it yourself.
# ==========================================================================
_note_ecosystem() {  # _note_ecosystem <manifest-file> <label>
  [ -f "$TARGET/$1" ] && _info "$2 detected ($1) — install its dependencies yourself; not run automatically."
}
_note_ecosystem Cargo.toml       "Rust"
_note_ecosystem requirements.txt "Python (pip)"
_note_ecosystem pyproject.toml   "Python (poetry/pip)"
_note_ecosystem go.mod           "Go"

# ==========================================================================
# Project hook: an executable `.worktree-setup` at the worktree root, if present, runs
# last, with cwd = the worktree root and WORKTREE_SETUP_MAIN / WORKTREE_SETUP_TARGET set to
# the main checkout / this worktree. It's for what this script can't know generically —
# typically building gitignored artifacts the tests load (a workspace package's dist/).
# Those are NOT shared from the main checkout on purpose: they're built from sources this
# branch may have changed. `.worktreeinclude` can't do it either: it only COPIES files and
# only fires for `claude --worktree`. The hook is the worktree's own (branch) copy and runs
# on EVERY invocation, so it must be idempotent; it must never write outside the worktree
# (in particular not into the shared node_modules). Its failure fails this script (exit 3)
# — a "ready" worktree whose tests then go red is the failure this hook exists to remove.
# ==========================================================================
HOOK="$TARGET/.worktree-setup"
if [ -e "$HOOK" ] || [ -L "$HOOK" ]; then
  [ -f "$HOOK" ] && [ -x "$HOOK" ] \
    || _die "project hook '$HOOK' exists but is not an executable file — chmod +x it (or remove it). Worktree is NOT ready." 3
  _info "running project hook: $HOOK"
  ( cd "$TARGET" && WORKTREE_SETUP_MAIN="$MAIN_WORKTREE" WORKTREE_SETUP_TARGET="$TARGET" "$HOOK" )
  HOOK_RC=$?
  [ "$HOOK_RC" -eq 0 ] || _die "project hook '$HOOK' failed (exit $HOOK_RC). Worktree is NOT ready." 3
  _info "project hook: ok"
fi

_info "done."
