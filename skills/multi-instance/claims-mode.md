# Claims mode (`CLAUDE_SUBTEAMS_MULTI_INSTANCE=claims`)

Reference file of the `multi-instance` skill. Read `SKILL.md` in this directory first: this file holds only what is specific to claims mode. Everything else there applies to both modes — the hooks (§2), commit-lock, gate-lock and the lock order, the mailbox, roster and polling (§3 → "The protocol you must follow"), subagents (§4), liveness (§5), scope (§6), residual risks (§7.6) and the instance cap (§1).

## When you are in claims mode

- `CLAUDE_SUBTEAMS_MULTI_INSTANCE=claims` is set — exactly the 1.50 behaviour; or
- `=1` in a work tree where worktree mode cannot run (unborn HEAD, `git worktree list` failing) — it falls back to claims (SKILL.md §1, `scripts/lib-mode.sh`).

The SessionStart line then reads `Active (mode: claims)`. Instances typically share one working tree; if they do use worktrees in this mode, claims are still mandatory and landing is still by hand (section 6 below).

## 1. Claim a file before editing it

`coord.sh claim --id <you> <path> [<path>...]`

- exit 0 — all listed paths are yours;
- exit 3 — at least one is held by a live peer. Then NOTHING from the batch is claimed (all-or-nothing). Do NOT edit the conflicting file; pick other work or coordinate via the mailbox.

Claims are **advisory**: they bind cooperating instances, not `--no-hooks` runs or external editors. Honor them, and do not treat "claimed" as "physically locked". `coord.sh claims` shows who holds what; poll before claiming (SKILL.md §3 → "Poll at coordination checkpoints").

## 2. Partition work by file/module up front

Each instance owns a distinct set of files, agreed before the work starts; claims make that ownership visible and checkable. Worktrees, if you use them in this mode, defer same-file conflicts to the merge — they do not prevent them.

## 3. Release when done with a file

`coord.sh release --id <you> <path> [<path>...]`, or `--all` at the end of a work unit, so peers can pick it up. Do not sit on a claim for a file you have finished. SessionEnd releases your claims too (best-effort, SKILL.md §2).

## 4. Claims and the commit test gate

Under a project test contract, the suites run on the shared working tree, so they see every instance's unfinished edits. A tracked file with unstaged changes outside your commit (staged changes a partial commit leaves out count the same when the suites saw them — SKILL.md §3 → "Commit under the commit-lock") is handled like this:

- claimed by another LIVE instance → a warning only ("suite ran with <file> modified by instance <id>"); the commit goes through;
- unclaimed → deny;
- claimed by you → deny;
- claimed by a dead or unregistered instance → deny;
- coordination state unreadable → deny (fail-closed).

So claim before editing, always: an edit you have not claimed denies a peer's commit. When the deny names a peer's unfinished file, the hint says to have that peer claim it (`coord.sh claim --id <its id> <path>`) — ask via the mailbox.

`subteams-tests status` knows which claims are yours only when told: `CLAUDE_SUBTEAMS_INSTANCE_ID=<you> subteams-tests status` (the gate itself takes your id from the session). Without it, your own claims read as foreign.

## 5. Dispatching subagents

Before dispatching a subagent to edit files, **claim those files yourself first**, and state in the brief (`using-subteams` §1.2) which files are claimed for it and which are off-limits. A subagent cannot meaningfully claim on its own — you own the claims for work you delegate.

## 6. Manual landing (SKILL.md §7.5)

What `subteams-land` replaces; in claims mode you land by hand:

1. Commit your work (under `commit-lock`).
2. `git rebase main` in your own worktree, with no lock held.
3. `coord.sh gate-lock -- subteams-tests run --all-auto`. The exit code is the gate; under a contract only `subteams-tests run` leaves a receipt. `--timeout N`: exit 75 = lock not free.
4. From the **main checkout** — found by `git worktree list --porcelain | sed -n 's/^worktree //p' | head -1`, never `awk` (spaces in paths) — assert `git branch --show-current` is `main`, then run `coord.sh commit-lock -- git merge --no-ff <branch>`. The assert is load-bearing: `git merge` run from your worktree prints `Already up to date.` at exit 0 and does nothing.
5. On a merge conflict: `git merge --abort` and redo from the rebase (step 2). Never resolve a conflict inside a `commit-lock` command.
6. Release claims after landing (`coord.sh release --id <you> --all`), then restart from the main checkout and run the project's gate if its restart does not.

Steps 3 and 4 take the two locks one after the other, never nested — the lock order is in SKILL.md §3 → "Serialize heavy gates with gate-lock".

## 7. Rules (claims mode)

1. Claim a file (exit 0) BEFORE editing it; never edit a file a live peer has claimed (exit 3).
2. Release claims when done with a file; release `--all` at the end of a work unit.
3. Claims are advisory — they coordinate cooperating instances, they do not enforce against external writers.
4. Pre-claim files before dispatching a subagent to edit them.
5. Land by hand (§6 above); all rules of SKILL.md §8 that are not worktree-only still apply.
