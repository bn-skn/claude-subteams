---
name: finishing-branch
description: Use when implementation is complete, all tests pass, and you need to decide how to integrate the work - guides completion of development work by presenting structured options for merge, PR, or cleanup
---

# Finishing a Development Branch

## Overview

Guide completion of development work by presenting clear options and handling chosen workflow.

**Core principle:** Verify tests, present options, execute choice, clean up.

**Announce at start:** "I'm using the finishing-branch skill to complete this work."

**Multi-instance note:** if `CLAUDE_SUBTEAMS_MULTI_INSTANCE` is active (`1` = worktree mode, or `claims`) and `coord.sh count` reports more than one live instance, Step 1 (tests) and Option 1 (merge) don't run standalone — in worktree mode Option 1 is **`subteams-land`** from your worktree (`claude-subteams:multi-instance` §7: rebase, suites under `gate-lock` on the exact tree, fast-forward under `commit-lock`; main never receives an untested tree; exit codes there). In claims mode follow the manual sequence in §7.5. Never `git checkout <base-branch>` from your worktree — it fails with `'main' is already used by worktree at …`. Options 2-4 are unchanged. Worktree cleanup (Step 5) is **not** unchanged: `subteams-land` removes nothing, and a native worktree is locked, so a bare `git worktree remove <path>` fails with `cannot remove a locked working tree`. Use `claude-subteams:using-git-worktrees` (Cleanup section) instead of Step 5 as written below.

## The Process

### Step 1: Verify Tests

**Before presenting options, verify tests pass** — the project's suites, not just its default test command (`claude-subteams:using-subteams` §6.7):

```bash
subteams-tests status            # which suite runs are recorded green for this content
subteams-tests run --all-auto    # unless status positively shows every auto suite green on it
```

Only a recorded green run on exactly this content replaces a rerun — "nothing missing" on a clean tree (nothing staged or modified) proves nothing, so in doubt run `--all-auto`. `opt-in` / `live` suites are not run — name them as skipped.

**If tests fail:**
```
Tests failing (<N> failures). Must fix before completing:

[Show failures]

Cannot proceed with merge/PR until tests pass.
```

Stop. Do not proceed to Step 2.

**If tests pass:** Continue to Step 2.

### Step 2: Determine Base Branch

```bash
git merge-base HEAD main 2>/dev/null || git merge-base HEAD master 2>/dev/null
```

Or ask: "This branch split from main - is that correct?"

### Step 3: Present Options

Present exactly these 4 options:

```
Implementation complete. What would you like to do?

1. Merge back to <base-branch> locally
2. Push and create a Pull Request
3. Keep the branch as-is (I'll handle it later)
4. Discard this work

Which option?
```

**Do not add explanation** - keep options concise.

### Step 4: Execute Choice

#### Option 1: Merge Locally

```bash
git checkout <base-branch>
git pull
git merge <feature-branch>
subteams-tests run --all-auto   # on the merged result; red → stop, do not delete the branch
git branch -d <feature-branch>
```

Then: Cleanup worktree (Step 5)

#### Option 2: Push and Create PR

```bash
git push -u origin <feature-branch>

gh pr create --title "<title>" --body "$(cat <<'EOF'
## Summary
<2-3 bullets of what changed>

## Test Plan
- [ ] <verification steps>
EOF
)"
```

Then: Cleanup worktree (Step 5)

#### Option 3: Keep As-Is

Report: "Keeping branch <name>. Worktree preserved at <path>."

**Do not cleanup worktree.**

#### Option 4: Discard

**Confirm first:**
```
This will permanently delete:
- Branch <name>
- All commits: <commit-list>
- Worktree at <path>

Type 'discard' to confirm.
```

Wait for exact confirmation. Then:
```bash
git checkout <base-branch>
git branch -D <feature-branch>
```

Then: Cleanup worktree (Step 5)

### Step 5: Cleanup Worktree

**For Options 1, 2, 4:**

```bash
git worktree list | grep $(git branch --show-current)
# If in worktree:
git worktree remove <worktree-path>
```

**For Option 3:** Keep worktree.

## Red Flags

**NEVER:**
- Proceed with failing tests
- Merge without verifying tests on result
- Delete work without confirmation
- Force-push without explicit request

**ALWAYS:**
- Verify tests before offering options
- Present exactly 4 options
- Get typed confirmation for Option 4
- Clean up worktree for Options 1, 2, and 4

## Integration

**Called by:**
- **claude-subteams:subagent-driven-dev** - After all tasks complete
- **claude-subteams:executing-plans** - After all batches complete

**Pairs with:**
- **claude-subteams:using-git-worktrees** - Cleans up worktree created by that skill
