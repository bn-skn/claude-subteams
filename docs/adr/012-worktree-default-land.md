# ADR-012: Worktree per instance, landed by `subteams-land` — main only receives a tested tree

**Status:** accepted
**Date:** 2026-11-21

## Context

Several Claude Code instances worked in ONE checkout. One instance committed another's files (shared index plus a commit without pathspec; twice in host-project). Claims were mandatory: without them the 1.50 commit gate denied a commit when foreign unclaimed edits sat in the tree (`tc_coord_foreign`), and the protocol had to partition work by file up front (spec 2026-06-17 §3.1, `multi-instance` §3.2). The landing protocol in `multi-instance` §7 was prose; prose rules fire about 40% of the time (measured 02.08.2026), and the one step that matters — merge from the main checkout, after a green gate — is the one an instance skips.

Owner decisions of 21.11.2026 (voice, autonomous run): each instance in its own worktree by default; any agent may edit any file; the branch owner resolves conflicts at landing; landing must keep `main` working; the flag stays, and where worktrees are impossible the claims mode of 1.50 remains. The host-project bot stays in the main checkout.

## Decision

- **R1 Mode is one function.** `scripts/lib-mode.sh: mi_mode` → `off | claims | worktree`. `=1` is worktree mode in a git repo with a resolvable HEAD (else claims); `=claims` is exactly 1.50; unset/`0`/`off` is silent. All places that tested `= "1"` call it; a test fails on any leftover literal. **`=1` changes meaning** (was claims) — a deliberate behaviour change, called out in CHANGELOG.
- **R3 Test before the fast-forward, not merge → test → revert.** After a rebase the tree of the merge commit equals the tree of the branch tip. `land` runs the suites on that tree in the worktree under `gate-lock`, builds the merge commit with `commit-tree`, and moves the target with `merge --ff-only` under `commit-lock`, checking that the target is still where the gate started. Only a tested tree reaches `main`. A red result is a rejected landing; `main` is untouched.
- **R6 The commit gate is not touched.** The 1.50 gate went through six review rounds and the owner closed the seventh. `land`'s own commits (rebase, merge) are invisible to the PreToolUse gate, so `land` checks itself: suites always; the test contract is read from the **target's** tip, and a changed contract block is a weakening finding; agent receipts (test-engineer / ui-tester) are required only when the rebase changed the branch's patch-id.
- **R7 First blocking hook of the subsystem.** `hooks/worktree-guard` (PreToolUse on the edit tools): worktree mode, ≥2 live instances, the file belongs to the MAIN checkout (longest-prefix match among `git worktree list` paths, because `claude -w` creates worktrees inside the main checkout) → warn once, then deny. Exempt: `CLAUDE_SUBTEAMS_MAIN_OWNER=1`, ignored paths, `.git/`. Any internal error allows. This reverses "hooks-as-quality-gates deferred" in `multi-instance` §6.
- **Conflicts:** the branch owner resolves them in his own worktree during the rebase with no lock held; `land` records who touched the files on the target. After a conflict resolution the suites run in full.
- **Test weakening:** `scripts/check-test-weakening.sh` (deleted tests, skip markers, suppressions, `|| true`, fewer assertions, contract changes); `land` refuses (14) without `--justify` / a trailer.
- **Cleanup:** `land` never removes the caller's worktree; only `--prune --dry-run` ships.
- **Bot commits stay outside the locks** (owner, 21.11): `land` re-checks the target after taking `gate-lock`, retries with a budget of 5 (exit 11), and the ff-only refuses if the ref moved.

## Alternatives considered

- **Second flag for isolation (`CLAUDE_SUBTEAMS_ISOLATION`)** — four combinations, half meaningless.
- **Switch to worktree mode automatically when ≥2 instances live** — circular: counting live instances needs registration, which is behind the flag; scanning `claude` processes is brittle and cannot tell Orca/IDE sessions; registering every plugin user unasked writes to `~/.claude/subteams` without consent. The flag stays opt-in.
- **R3: merge → test → `git reset --hard`** — the main checkout hosts the bot and its uncommitted edits; reset destroys them. Rejected.
- **R3: merge → test → `git revert -m1`** (the order the owner first described) — `main` is red for the minutes the suites run; the bot can restart from it; extra history. Kept only as the idea behind the cut `--verify-main` (BACKLOG).
- **R6: teach the commit gate `git merge` / `rebase --continue`** — that is the seventh gate round. **Check nothing beyond suites** — a conflict resolution is new code with no checking agent. **Contract from the branch tip** — a branch could commit a weakened contract first and land red code as green.
- **R7: deny at once** — an instance that started in main before peers arrived loses a turn unexplained. **Warning only** — prose, ~40%. **Key by session cwd** — an instance in a worktree editing main by absolute path would pass.
- **Bot in a worktree** — it starts from the main checkout's `dist/`; rejected by the owner.
- **Bot commits under `commit-lock`** — declined by the owner; accepted cost is retries.
- **Avoid retries by an exclusive window / writer lock on main** — contradicts the previous point.

## Consequences

- **Pro:** no shared index between instances, no claims, no work partitioning; the check that matters is a command with exit codes instead of prose; `main` never holds an untested tree; guard turns "edit the wrong checkout" from a 40% reminder into a refusal.
- **Con:** each landing is a full suite run (host-project: vitest ~2.5 min, e2e ~4 min) while others queue on `gate-lock`; a moving `main` repeats it.
- Docs and tests: spec 2026-06-17 §3.1 ("explicit exclusion layer up front") and `multi-instance` §6 are superseded for worktree mode; claims mode keeps them.

## Honest residuals (not closed)

- Writers outside the locks (the bot) cost retries; a commit between the re-read and the ff makes ff-only refuse (13), the ref never moves wrongly.
- Project git hooks do not run on the `commit-tree` merge commit; the commit gate does not see `land`'s commits.
- The guard does not catch Bash writes or external editors.
- The weakening justification is self-declared.
- Worktree setup for projects with nested packages needs the project's `.worktree-setup` hook (branch code, runs on setup).
- `land` is local: no push/PR. Orca's launch method, `claude -w --tmux` on the VPS and `.claude/worktrees/` ignore status were not spiked.
- Rollout order in host-project: `CLAUDE_SUBTEAMS_MAIN_OWNER=1` in the bot's environment BEFORE `plugin update`, or the guard may deny the bot's edits.
- **Rollback:** plugin 1.50.2; guard only → `CLAUDE_SUBTEAMS_MULTI_INSTANCE=claims`; `land` → do not call it, the manual protocol (`multi-instance` §7.5) works.

## Related

Plan: `docs/plans/active/2026-11-21-worktree-default-1.51.0.md` (§3 decisions, §10 plan defense, §11 owner decisions override earlier sections). Files: `scripts/lib-mode.sh`, `scripts/land.sh`, `bin/subteams-land`, `scripts/check-test-weakening.sh`, `hooks/worktree-guard`, `scripts/worktree-setup.sh`, `skills/multi-instance/SKILL.md`. Builds on ADR-011 (receipts bound to the tree) and spec `docs/specs/2026-06-17-multiinstance-coordination.md`.
