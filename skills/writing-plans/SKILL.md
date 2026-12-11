---
name: writing-plans
description: Use when you have a spec or requirements for a multi-step task, before touching code
---

# Writing Plans

## Overview

A plan fixes WHAT gets built and how we will know it is right: which files change and why, the interfaces between them, the acceptance criteria and the tests that prove them. It does not contain the implementation — the developer agent writes the code, and the plan is defended (Full pipeline Step 3) on its decisions, not on drafted code. Write it for a skilled engineer who knows nothing about this codebase or domain. DRY. YAGNI. Adversarial testing by default, TDD when the user asks.

**Context:** If using the Full pipeline, create a feature branch (or worktree for parallel work) before writing code.

**Save plans to:** `docs/plans/active/YYYY-MM-DD-<feature-name>.md`
- (User preferences for plan location override this default)

**Roadmap:** if the project keeps a subteams roadmap (`docs/ROADMAP.md` with `<!-- subteams:roadmap -->`), a plan for scheduled work names its roadmap item in the header (`**Roadmap:** M<n> / <sector> / <item>`); a newly scheduled feature is added to its milestone first. Fixes and unscheduled work get no item (`living-plan` §7).

**Contract artifact (two weights):** if any risk-trigger fires (using-subteams §6) or a single feature spans multiple sessions, author a **light contract** (`docs/plans/active/IMPL-PLAN-<slug>.md`: scope / acceptance criteria / non-goals) per the `living-plan` skill. Escalate to the **full package → criterion matrix** only for multi-package (≥2) or TZ-with-acceptance work. A risk-trigger mandates the artifact, not a deeper pipeline; trivial single-session work gets nothing.

## Scope Check

If the spec covers multiple independent subsystems, it should have been broken into sub-project specs during brainstorming. If it was not, suggest breaking this into separate plans — one per subsystem. Each plan should produce working, testable software on its own.

## File Structure

Before defining tasks, map out which files will be created or modified and what each one is responsible for. This is where decomposition decisions get locked in.

1. Design units with clear boundaries and well-defined interfaces. Each file should have one clear responsibility.
2. You reason best about code you can hold in context at once, and your edits are more reliable when files are focused. Prefer smaller, focused files over large ones that do too much.
3. Files that change together should live together. Split by responsibility, not by technical layer.
4. In existing codebases, follow established patterns. If a file you are modifying has grown unwieldy, including a split in the plan is reasonable.

This structure informs the task decomposition. Each task should produce self-contained changes that make sense independently.

## Testing Strategy

**Default: Adversarial testing** — write implementation first, then write tests that actively try to break it. Focus on edge cases, boundary conditions, error paths, and unexpected inputs. The goal is to find bugs, not confirm happy paths.

**Optional: TDD** — if the user explicitly requests TDD, follow the red-green-refactor cycle: write the failing test first, implement minimal code to pass, then refactor. Only use TDD when the user asks for it.

In both approaches, every task names its test cases — the behavior, edge cases and failure paths each test must pin down — not the test code.

## Task Granularity

A task is one coherent change a developer can finish and verify in one dispatch: a module, a function with its callers, a migration with its rollback. Smaller is better when it lets tasks run in parallel (disjoint write sets); larger is fine when splitting would leave a task that cannot be verified on its own.

## Plan Document Header

**Every plan MUST start with this header:**

```markdown
# [Feature Name] Implementation Plan

> **For agentic workers:** execute this plan task by task per `claude-subteams:using-subteams` §6.8. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** [One sentence describing what this builds]

**Architecture:** [2-3 sentences about approach]

**Tech Stack:** [Key technologies/libraries]

**Roadmap:** [M<n> / <sector> / <item> — only for scheduled work in a project with a subteams roadmap]

---
```

## Task Structure

````markdown
### Task N: [Component Name]

**Files:**
- Create: `exact/path/to/file.py` — what it is responsible for
- Modify: `exact/path/to/existing.py:123-145` — what changes and why
- Test: `tests/exact/path/to/test_file.py`

**Interface:** the signatures, types, data shapes or messages other tasks rely on — exact names (`parse_order(raw: bytes) -> Order`, raises `OrderError`). Code only where a fragment is the clearest way to fix a contract (a type, a schema, a regex).

**Acceptance:**
- [ ] observable behavior 1 — how it is checked
- [ ] edge case / failure path — expected outcome

**Tests:** the cases that prove the acceptance lines (happy path, boundaries, invalid input, concurrency where relevant). Command: `pytest tests/exact/path/to/test_file.py`.

**Risk point:** yes — security boundary | migration | schema or data invariant | money | public contract (omit the line when none; such a task is reviewed when it lands — using-subteams §6.8)

**Notes:** constraints, patterns to follow (file:line of an existing example), what NOT to touch.
````

Commits are not plan steps: the orchestrator commits after the pipeline's review and test gates (using-subteams §6.7, Critical Rule 1).

## No Placeholders

Every task carries what a developer needs to start without guessing. These are **plan failures**:
- "TBD", "TODO", "implement later", "fill in details" (an acceptance criterion that is genuinely unknown is marked `**TBD — unresolved**` and asked about — `living-plan`)
- "Add appropriate error handling" / "add validation" / "handle edge cases" — name which errors, which inputs, which cases
- "Write tests for the above" without the cases
- "Similar to Task N" — repeat what matters; tasks may be read out of order
- References to types, functions or methods no task defines

## Risks & Nuances Section (Mandatory)

Every plan MUST include a Risks & Nuances section after the task list:

```markdown
## Risks & Nuances

### Known Risks
- [Risk]: Description, probability (low/medium/high), impact, mitigation

### Non-Obvious Behavior
- [Nuance]: What might surprise the implementer or reviewer

### Dependencies
- [Dep]: What this feature depends on, what depends on it, migration concerns

### Rollback Plan
- How to revert if things go wrong (git revert, data migrations, API contracts, external state)
```

If you cannot identify ANY risks — you have not thought hard enough. Re-read the plan and consider: what if the network is down? What if the data is malformed? What if two users do this simultaneously? What if the dependency changes its API?

## Optional Sections (risk-triggered — not default ceremony)

Three sections are added to the plan ONLY when a specific risk-trigger fires. They are not written by default: a change that is not user-facing, touches no schema, and adds no API gets **none** of them. Do not pad a plan with empty stubs — omit the section entirely when its trigger is absent.

- **`## User Stories`** — write when the feature is **user-facing**. One story per user-visible behavior: `As <role>, I want <action>, so that <value>`, each with its own acceptance criterion. The ui-tester drives each story as a flow in its live review of the changed screens (`agents/ui-tester.md`), so vague stories produce a vague check.
- **`## Data Design`** — write when the change **alters the database schema**. Cover affected tables/fields, indexes, and the migration (forward + rollback). Follow the `database-design` skill for modeling guidelines.
- **`## Interface Contract`** — write when the change **introduces or changes a public API**. Reference the contract in `docs/openapi.yaml` (the source of truth), and follow the `api-design` skill. Do not restate the whole spec inline — link it.

When in doubt **about the trigger itself** — is this feature user-facing? does this change touch the schema? — treat that one section as required (the same bias-toward-review the pipeline uses). General uncertainty about the task is NOT a trigger and never justifies adding all three. Never invent a trigger to justify a section the task does not need.

## Remember
- Exact file paths, exact interface names
- Acceptance criteria and test cases in every task — the implementation is the developer's
- Exact commands with expected output

## Self-Review

After writing the complete plan, look at the spec with fresh eyes and check the plan against it. This is a checklist you run yourself — not a subagent dispatch.

- [ ] Risk-triggered sections present where their trigger fired: user-facing → `## User Stories` (each story has its acceptance line), schema change → `## Data Design`, new/changed public API → `## Interface Contract`. And absent where no trigger fired — empty stubs are worse than nothing.

1. **Spec coverage:** Skim each section/requirement in the spec. Can you point to a task that implements it? List any gaps.
2. **Placeholder scan:** Search your plan for red flags — any of the patterns from the "No Placeholders" section above. Fix them.
3. **Interface consistency:** Do the types, method signatures, and property names you used in later tasks match what you defined in earlier tasks? A function called `clearLayers()` in Task 3 but `clearFullLayers()` in Task 7 is a bug.

If you find issues, fix them inline. No need to re-review — just fix and move on. If you find a spec requirement with no task, add the task.

## Execution Handoff

After saving the plan, execute it per `using-subteams` §6.8 (tasks to developer agents, one review of the whole change, plan-of-record upkeep). Under an active autonomy grant, `autonomous-loop` drives them without the stop for decisions, keeping its own per-item review floor.
