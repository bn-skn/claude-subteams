---
name: autonomous-loop
description: Use ONLY when the operator explicitly grants autonomy or requests loop-mode in the current message — writes the run record (living-plan §3a) and holds the Autonomy Mode mechanics (grant, hook enforcement, checkpoints, failure classes) for any autonomy run, looped or not; with loop-mode it drives an in-session prompt→act→verify→continue cycle over an active IMPL-PLAN. Never ambient, never self-activated. NOT for a bare "continue" / "keep going" / "продолжай" without an active autonomy grant.
---

# Autonomous Loop

## Overview

An in-session cycle that walks an active IMPL-PLAN item by item — take the next open item, run it through the pipeline, prove it with a mechanical checker, mark it, continue — without a human pause between items. Autonomy Mode (below) is the grant machinery, caps and hook enforcement; the loop adds the outer "next item" step on top of it.

**Announce at start:** "I'm using the autonomous-loop skill to work this plan under the active autonomy grant."

**This skill adds NO new permissions.** It reuses the autonomy contract, `autonomy-gate` hook, and `autonomy-check.sh` checkpoints verbatim. If any of those is absent or stale, you are not in a loop — you are interactive.

## Activation Contract (both required, no exceptions)

A loop runs only when BOTH hold, checked against real state, not memory:

1. **Explicit loop request in the CURRENT operator message** — "work the plan autonomously", "loop through it", or equivalent. A grant from an earlier turn does not re-arm the loop.
2. **A fresh autonomy run record** in the active contract (`living-plan` §3a: grant, criteria snapshot, scope globs, base commit, session id, expiry, caps). Same record `## Autonomy Mode` below requires. No record / expired / session mismatch → **do not loop**: run interactively, ask and wait.

Missing one → announce which, then fall back precisely: **an explicit autonomy grant in the current message but no loop request, with a valid run record** → `## Autonomy Mode` WITHOUT the outer loop, executing the plan per `using-subteams` §6.8 (the grant is alive — don't waste it by dropping to interactive; a record alone, without a grant in the current message, is stale — interactive); **no valid record** → interactive flow, ask and wait. Never improvise a grant.

## Autonomy Mode (with or without the loop)

> **This section is the one home of Autonomy Mode (ADR-007). It applies ONLY inside an explicitly granted autonomy run — with this skill's outer loop or without it. Interactive readers: skip it; nothing here changes the default ask-and-wait flow.**

Autonomy is the manual pipeline minus the stop for decisions, plus hook-enforced scope and caps and evidence-carrying checkpoints. It is never ambient.

**Activation contract.** A run is autonomous only when BOTH hold: (1) the operator grants it explicitly **in the current message**, and (2) a run record is written into the active contract (`living-plan` §3a: grant, criteria snapshot, scope, base commit, session, expiry, caps). No record, a stale/expired one, or a session mismatch → interactive: ask and wait. **Never continue on a remembered grant.**

**Enforcement layers (honestly labeled):**
- **HOOK = enforcement.** `autonomy-gate` (PreToolUse) blocks an out-of-scope or cap-exceeding edit *before* it lands for the file-writing tools (Edit/Write/MultiEdit/NotebookEdit — it resolves `tool_input.file_path`, or `tool_input.notebook_path` for NotebookEdit, and pre-checks it against scope before the edit runs; both the target path and the record path it's compared against are canonicalized — `realpath -m`/`readlink -f` — so a relative path, a `../` round-trip, or a symlink alias cannot dodge the record-edit deny). For **Bash it is post-hoc only for arbitrary side effects**: there is no single reliable target to pre-check, so a Bash-caused violation is caught on the *next* gate call (the diff vs base already shows it), not before the command runs — do not read this as pre-hoc-blocking arbitrary Bash side effects. The hook additionally does a narrow, **BEST-EFFORT** pre-hoc pattern-match on the Bash command text for the record's own filename or the literal `autonomy-run` marker and denies a match — this raises the bar, it does NOT close the general Bash-record-write vector (indirection via variables, python/base64, heredocs, or other unrecognized shell constructions still evades it; that residual is a deferred operator decision, not solved). The run record itself is not agent-editable while a run is active — the hook denies any edit targeting it. Inert when `CLAUDE_SUBTEAMS_AUTONOMY` is unset.
- **`scripts/autonomy-check.sh` = checkpoint evidence**, not prevention — it evaluates scope/caps and, via `scripts/autonomy-check.sh --checkpoint`, appends the script-authored `AUTONOMY_CHECKPOINT:` audit line (nothing derives caps from it — caps are total-run, cumulative from the base commit, recomputed fresh from git every call).
- **Prose = behavioral protocol** (re-hydration, kill-switch, self-assessed risk-triggers): posture, not structure. Do not mistake it for a gate.

**Verifiability precondition.** A task with no external verifier — a deterministic exit code (tests/lint) or, for high-stakes runs, the rare Codex adversary anchored to the written criteria — is **not eligible** for autonomy. Run it interactively.

**Checkpoint.** Every milestone in autonomy is a **non-blocking evidence checkpoint**: run `scripts/autonomy-check.sh --checkpoint` (≥1 deterministic exit code), which records the script-authored audit line, and **continue unless a blocker class fires**. The exit code is the gate, not your judgment.

**Failure classes:**

| Class | Trigger | Action |
|-------|---------|--------|
| operator-decision-required (STRUCTURAL) | cap-exceeded OR out-of-scope path — caught by the hook before the edit for file-writing tools; at the next checkpoint for Bash side effects; also any `autonomy-check.sh` red, a red already present at the base commit, and a fix that would weaken or delete a test this run did not break | STOP; hand to operator |
| external-evidence-required | a material claim needs a verifier not yet run; a red caused by the environment or an external service | run it; if impossible, STOP |
| reviewer-disagreement | **END-OF-RUN only as a blocking gate** — the pipeline's review still runs — per item in the loop, per change under §6.8 (the review floor holds inside autonomy); what is deferred is *resolving reviewer disagreements* as a mid-run blocking checkpoint | batch unresolved disagreements, surface at run end |
| local-fixable | error the run can resolve itself, with evidence | fix, re-verify, continue |
| informational | note, no decision | log, continue |

**Kill-switch & re-hydration (behavioral protocol).** Any operator message mid-run = an immediate operator-decision-required checkpoint at the next tool boundary. On any compaction / context loss, re-read the contract + rails before the next action; if the grant+scope record is not recoverable verbatim, revert to interactive.

**Env / caps.** `CLAUDE_SUBTEAMS_AUTONOMY` (gate on/off) · total-run, cumulative-from-base `CLAUDE_SUBTEAMS_AUTONOMY_MAX_FILES/LINES` (default 10/400). Grant expiry is the wall-clock bound.


## The Cycle

Repeat while the grant is alive and open items remain:

1. **Select** the first item marked `[ ]` in the active IMPL-PLAN (`docs/plans/active/IMPL-PLAN-*.md`).
2. **Execute** it through the pipeline matching its scope (using-subteams §6). The per-item review is deliberate for an unattended run — §6.8's single review of the whole change applies outside the loop. Fix rounds inside an item follow `using-subteams` §6 Review of fixes; checkpoint reds below follow the same until-green rule; the delta-round cap does not stop an item here — fixes continue until a round is clean, changing tactic after the third (`using-subteams` §6). The bound is the grant: its expiry (always set) and its caps; the caps count the net diff from base, so a fix that flips the same lines back and forth never reaches them — expiry is what ends such a loop. Every tactic change and its result goes into the Final Report. Non-negotiable review floor:
   - Any logic change → **code-reviewer** (mandatory).
   - Security-sensitive or breaking-change item → the **full critic set** — code-reviewer + architecture-guard + devils-advocate, plus **GPT cross-review when Codex is available** (`cross-review` skill; Codex down → Claude-only, never block).
   - Spawn reviewers per the reviewer-name rule (using-subteams §2, `cross-review`): no custom name, or a name containing `code-reviewer`, so the review-gate marker resolves.
3. **Checkpoint (mechanical, real output only)** — run all of, and read their actual output:
   - project typecheck / build (e.g. `tsc --noEmit`) and the project test command;
   - `scripts/check-plan.sh` (plan integrity + status rollup);
   - `scripts/autonomy-check.sh --checkpoint` (scope/caps + script-authored `AUTONOMY_CHECKPOINT:` audit line).
   The deterministic exit codes are the gate, not your judgment. A checkpoint you cannot show output for did not happen.
4. **Branch on the result:**
   - **Green** (all exit 0, no critical or important review finding open, the last delta round clean, if one ran) → flip the item to `[x]`, update the Rollup (and the subteams `docs/ROADMAP.md` / `docs/SPEC.md` when the item closes a roadmap item, `living-plan` §7), go to the next item.
   - **Red** → classify it first by the `## Autonomy Mode` failure table. Any red from `autonomy-check.sh` (scope, cap, expiry, session, base) is operator-decision-required: stop. So is a red that was already red at the base commit, and a fix that would weaken or delete a test this run did not break. A red typecheck, test or `check-plan.sh` that the run caused is fixed until green (operator decision 11.12.2026): re-dispatch with the failure evidence and re-run the checkpoint; after the second failed attempt change tactic — the root-cause pass of `systematic-debugging`, a stronger model, splitting the item — and each further attempt tries a tactic not yet tried. Every attempt and its result goes into the Final Report. Stop only on a blocker class: the fix needs an operator decision (an acceptance-criteria change, a file outside the scope), the red comes from something the run cannot fix (environment, an external service — external-evidence-required), or the grant's limits, expiry first.

## Run-End Review

Per-item reviews do not see how the items fit together. When the loop halts because the plan is closed, before the Final Report:

1. **Suites** — the project's full test command (`subteams-tests run --all-auto` where the project has a test contract), real output read.
2. **Whole-run review** — code-reviewer on the whole run diff — `git diff <sha>`, where `<sha>` is the value of the run record's `AUTONOMY_BASE_COMMIT:` line, working tree included, plus the untracked files the run created (`git status --porcelain`, given to the reviewer by path); an empty diff after a run that closed items means the base is wrong: stop and report, never read it as clean — with the plan's acceptance criteria in the brief; the full critic set (plus GPT when Codex is available) when any item in the run was security-sensitive or breaking.
3. **Findings and red suites are fixed until clean** — the same delta rounds as inside an item (`using-subteams` §6 Review of fixes), without a stop at the cap, inside the grant's scope and caps; then `scripts/autonomy-check.sh --checkpoint` once more.

On a blocker halt or an exhausted or expired grant, still run steps 1–2 — they only read — and report the findings unfixed; on the kill-switch skip the review and say so. What the grant's limits leave unfixed goes into the Final Report.

## Plan Rewriting (living-plan bounds)

Living-plan evolution is allowed inside the loop — but the write-once line holds:

- **Agent-owned, free to change:** add items, split an item into finer items, progress markers, Rollup, checkpoint evidence.
- **Operator-owned, loop-STOPPING:** acceptance criteria are immutable after approval. A needed change is an append-only `REVISED: <what> — <why> — "<operator ack quote>"` — which requires an operator ack, which means **the loop stops and escalates**. You cannot self-approve a criteria change and keep looping.

## Stop Conditions

Halt the cycle immediately on any of:

- **Plan closed** — no `[ ]` items remain → Run-End Review, then the Final Report.
- **Blocker** — any `## Autonomy Mode` blocker class (operator-decision-required, external-evidence-required). The read-only steps of the Run-End Review still run.
- **Grant exhausted or expired** — caps hit (the `autonomy-gate` hook blocks the offending edit structurally) or wall-clock expiry passed. The read-only steps of the Run-End Review still run.
- **Kill-switch — ANY operator message.** A message mid-loop is an immediate stop at the next tool boundary (same rule as `## Autonomy Mode`). If you were mid-item, report state and wait; do not push through.

## Continuation Is Behavioral, Not Hooked

Continuation is a **posture**: "while the grant is alive and open items remain, do not end the turn — select the next item and keep going." There is **no Stop-hook nudge** and none is to be added (operator decision 13.07, plan header of `docs/plans/2026-07-13-subteams-1.32-research.md` — supersedes P8 rule 4's conditional allowance: a Stop-hook that re-injects context risks eating the operator's answer and provoking unwanted work). The loop lives entirely in your own control flow, bounded by the stop conditions above.

## Re-hydration

On any compaction or context loss mid-loop: re-read the contract + run record + rails before the next action. If the grant/scope record is not recoverable verbatim, **revert to interactive** — do not resume the loop from a remembered grant.

## Final Report

When the loop halts (for any reason), report:

1. **Item table** — each plan item touched, final status (`[x]` / `[ ]` / blocked), and why it stopped where it did.
2. **Checkpoint evidence** — the `AUTONOMY_CHECKPOINT:` lines and the checker exit codes per item (real output, not "passed").
3. **Plan rewrites** — every item added or split, and any escalated `REVISED:` criteria request.
4. **Halt reason** — which stop condition fired.
5. **Run-end review** — suites output, reviewers and verdict, findings fixed, anything left open and why (or why the review did not run).

## Integration

- **`## Autonomy Mode` (this file)** owns the grant/hook/checkpoint mechanics; the loop sections only add the outer cycle. When they seem to conflict, Autonomy Mode wins **on grant/checkpoint mechanics only** — the review floor (using-subteams §0 rule 2: any logic change → code-reviewer) is not mechanics and always holds; its "END-OF-RUN" row defers *resolving reviewer disagreements*, never the reviews themselves.
- **claude-subteams:living-plan** — §3a run record schema, write-once criteria, Rollup.
- **claude-subteams:cross-review** — critic set and Codex availability rules for security/breaking items.
- **claude-subteams:using-subteams** — §6 pipeline scoping, §6.8 plan execution, §2 reviewer-name rule.
