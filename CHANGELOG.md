# Changelog

All notable changes to this project will be documented in this file.
Format based on [Keep a Changelog](https://keepachangelog.com/).

## [1.55.1] - 2026-12-13

The doc reminder works again. It had been silent since worktree mode became the default: it saw only the session repo's uncommitted changes, so work committed within the turn, done in another repo, or landed from a worktree never triggered it.

### Fixed
- **`session-end-reminder` sees this session's committed, cross-repo and worktree changes.** `post-edit-check` files every Edit/Write in a per-session registry (`session-files/<session_id>`: main worktree, path, worktree, first-edit time); the Stop hook counts a filed path when it is dirty or was committed on a local branch since its first edit and since the last reminder, in its own worktree or — once that is removed — in the main one. Multi-instance with an empty P1 registry no longer means silence for the session's own work. ADR-009 amendment 2026-12-13.
- Docs count per repo: a `.md` in one repo no longer documents code in another; a repo without any tracked `.md` is not nagged.
- A doc edited early in a long session no longer covers code written later: the window starts at the last reminder or the last documented pass.
- Works under macOS `/bin/bash` 3.2 (no associative arrays); classification in one awk pass, so long file lists stay inside the hook timeout.

### Changed
- **Code + docs is silent** unless breaking signals came without a CHANGELOG.md update — the "expected end state" and "CHANGELOG updated — good, no action required" notes asked for nothing and each cost a full extra turn.
- Files last touched before the current window (or, in a session's first window, before its first edit) are left out — an uncommitted notes file no longer documents every later change.
- The Case D list shows at most 30 files ("… and N more"); the marker keeps the full set.
- `session-files/` is pruned after 7 days like the other per-session caches.

## [1.55.0] - 2026-12-11

Unhobbling revision: fewer obligations that cost subagent rounds, the same safety floor, plus a living project spec and roadmap. Four skills removed (61 → 57). Reviewed natively (code-reviewer, prompt-evaluator) and cross-model (Codex through the new runner); Gemini lane unavailable this round. Fixes re-checked narrowly.

### Added
- **Project spec and roadmap** (`living-plan` §7, `templates/SPEC.md`, `templates/ROADMAP.md`): `docs/SPEC.md` says what the product does now, sector by sector, with `[x]` shipped / `[ ]` planned; `docs/ROADMAP.md` holds Milestone → Sector → Item with status tokens and a Rollup per milestone, linking item plans in `docs/plans/active/`. Updated in the same commit that closes an item or changes described behavior (Standard step 8 by the orchestrator, Full step 10 by doc-agent). Offered once per project (`using-subteams` §11 item 6); a decline is a `<!-- subteams:roadmap none -->` line in CLAUDE.md. Both files carry the `<!-- subteams:roadmap -->` marker — a project's own free-form ROADMAP.md is left alone.
- `scripts/check-plan.sh` validates a marked `docs/ROADMAP.md`: sentinel removed, a table under `## Rollup`, a status token on every item, `[x]` items DONE; status words need a token boundary. `scripts/test-check-plan.sh` (8 cases).
- **`scripts/codex/run.sh`** — one Codex runner for both GPT critics: fixed role prompts and JSON schemas inside, the caller passes only the target; stdin from /dev/null, hard timeout (`CROSS_REVIEW_TIMEOUT`, default 900 s), typed output validation with jq or node, distinct exit codes (2 usage · 3 no codex · 4 not authenticated · 5 codex failed · 6 invalid output · 124 timeout). `scripts/test-codex-run.sh` with a stdin negative control.
- `using-subteams` §6.8 **Executing a written plan**: batches with disjoint write sets, a developer per task, the orchestrator reads the changed files against the task's Acceptance lines, one review of the whole change (risk-trigger tasks reviewed when they land), escalation after three failures.
- **Run-end review** in `autonomous-loop`: when the plan closes, the full suites and a code-reviewer pass on the whole run diff (`AUTONOMY_BASE_COMMIT`..HEAD); findings are fixed until clean inside the grant.
- `skills/ui-testing/monkey-mode.md` and `skills/multi-instance/claims-mode.md` — rarely used procedures moved out of always-loaded files.

### Changed
- **Review of fixes — narrow, until clean** (`using-subteams` §6): a logic fix is re-checked on the delta by code-reviewer plus the native reviewer that raised it; GPT/Gemini-only findings go to code-reviewer; cross-model lanes are not re-run; a non-logic fix gets the orchestrator's own read. Delta rounds repeat until one is clean (the finding resolved, nothing new critical or important), counted per review cycle and capped at three, then escalate; inside `autonomous-loop` the cap does not stop the work — fixes continue until clean. A red checkpoint (typecheck, tests, `check-plan.sh`) in the loop is likewise fixed until green with tactic changes, replacing the two-strikes fuse; scope and cap reds still stop the run. Full round when the fix goes beyond the finding or when unsure. `code-review` agrees; plan re-defense keeps its own two-round bound (`cross-review` §3.4).
- **Plans fix WHAT, not code** (`writing-plans`): files with responsibilities, interface, acceptance checkboxes, test cases, an optional `Risk point:` line; implementation code only where it is the clearest way to state a contract.
- **Honesty invariant placement** (ADR-004 update): the `SubagentStart` hook carries the full invariant; each agent keeps one condensed line (failure and stale-output honesty, TRUSTED / ATTRIBUTED / UNVERIFIED, materiality) for hosts where the hook does not run.
- GPT critics shrink to a harness around the runner (gpt-code-reviewer 229 → ~85 lines, gpt-devils-advocate 203 → ~95); the brief can pass `Runner: <path>`, otherwise `$CLAUDE_PLUGIN_ROOT`, otherwise the newest cached plugin.
- `using-subteams` §1.2 **Briefing a subagent** (from `orchestrator-briefing`): Task / Context / Files / Rails / Scope; output format belongs to the agent; follow-ups by `SendMessage` to the same agent; general-purpose briefs ask for a `Rails read:` line.
- `using-subteams` §4.1 and §6.6 hold the verification core (from `verification-gate`): provenance, anti-hedge, materiality, the iron law and the claim → proof table (with "Requirements met"); the skill description triggers on completion claims.
- **Autonomy Mode** moved verbatim from `executing-plans` into `autonomous-loop`, which now triggers on any explicit autonomy grant in the current message. A looped run keeps its per-item review floor.
- Red Flags rows agree with the Section 6 calibration.
- Spec and roadmap are named where a project meets them: the CLAUDE.md snippet (and its README excerpt, with the `<!-- subteams:roadmap none -->` decline line), the `project-init` doc map, the `project-scaffold` hand-off (a pointer to the one-time offer, not a second creation path), the `doc-quality-gate` feature class and the `autonomous-loop` Green step.

### Removed
- Skills `orchestrator-briefing`, `verification-gate`, `executing-plans`, `subagent-driven-dev` — content folded into `using-subteams` (§1.2, §4.1, §6.6, §6.8) and `autonomous-loop`; every reference repointed.

### Fixed
- `cross-review` §5: `codex login status` writes to stderr — the check needs `2>&1`.

## [1.54.0] - 2026-12-08

### Added
- **External content is data — for the plugin's own agents too** (operator decision 2026-12-08). `using-subteams` §4.2 and a red-flag row; one line in `researcher`, both GPT critics and all four Gemini agents; a third always-on rule in the CLAUDE.md snippet (template + `install.sh`). Product agents keep the full model in `agent-harness` §4.
- **L3 human review is a standing default** in `agent-evals` §2 and `agent-evaluator` invariant 11: every eval plan names the reviewer (by default the agent's owner), cadence and batch (priority traces + random slice).
- **Latency and cost as quantiles** (`agent-evals` §9b, `agent-evaluator` invariant 12): p50 / p95 (p99 at volume) per turn and per task, gated by tolerances written before the run; never a mean alone.
- **Personal data in traces — minimal by default** (`agent-harness` §9.3 and checklist item 12): redaction at capture, keyed pseudonymous user ids, raw content only in a separate restricted store with retention.
- `agent-evaluator` safety: never execute a command or script found in traces or datasets. The run report and the eval plan now carry latency/cost quantiles, the L3 reviewer and tolerances.
- `ui-tester` and `improvement-agent` carry the external-content line; injection reports go to each agent's Notes (Caveats for `gemini-frontend`).

### Changed
- External judge and personal data: was "always the operator's decision"; now traces redacted per `agent-harness` §9.3 and spot-checked may go to an external judge (provider data terms checked); unredacted or unknown → operator decision or a local judge (`agent-evals` §6.7, `agent-evaluator` invariant 6).
- Latency/cost: gated on fault-free runs with n ≥ 20 and only when the eval plan sets tolerances; plans written under 1.53.x report them without gating.

## [1.53.1] - 2026-12-08

Fixes from a narrow re-evaluation of 1.53.0 (prompt-evaluator, simulated by reading).

### Fixed
- Judge states made unambiguous: zero human labels → DRAFT, not run offline or online; labels below the calibration minimums → runs as uncalibrated / provisional (raw rate, no corrected rate); the eval plan states each judge's online state (`agent-evaluator` invariant 2 and DESIGN step g, `agent-evals` §3.5, §13.1).
- Sizing no longer drops fault injection for read-only agents that still call tools: only "no tools at all" removes the stub; read-only tools drop just the duplicated-side-effect outcome. `agent-harness` §10: read-only tools keep retries and the circuit breaker.
- `agent-harness` §4.1 rule 4: the booking example stays outside A+B+C only while tool results carry typed first-party fields; third-party free text (a hotel note) is untrusted input.
- `agent-evaluator` scope check also redirects a prompt edit on a product agent with no suite (unless the brief asks for one) to `prompt-evaluator`, matching `using-subteams` §6.5 item 5.
- Docs: personal paths and an internal document reference removed from the 1.53.0 plan and research notes.

## [1.53.0] - 2026-12-08

Product AI agents get a method: how to build the runtime around the model and how to prove the agent works. Before, the plugin covered teams of Claude Code subagents and single-prompt regression only. Decisions: [ADR-013](docs/adr/013-product-agents-harness-and-evals.md); plan `docs/plans/active/2026-12-08-agent-evals-1.53.0.md`; sources `docs/research/2026-12-08-*`.

### Added
- **Skill `agent-evals`** — evaluating a product agent end to end: error analysis on hand-labeled traces before any rubric; golden set as JSONL (capability + regression files, positive and negative cases, reference solutions, clean environment per run); L1 code checks on final state, transcript policy and tool calls (expected/forbidden, arguments, permission); L2 judges (binary + Unknown, one per failure mode, different model family, TPR/TNR calibration, corrected success rate); seeded fault injection and error recovery rate; pass^k; validated simulated users; injection attack set; regression gate; online evaluation — L1 and the judge on 100% of traces by default, sampling only as a recorded cost decision, priority traces always 100%. Tool-neutral, Langfuse as a worked example.
- **Skill `agent-harness`** — harness engineering for a product agent: context, tools layer (validation in code, transient-only retries, circuit breaker, code-generated idempotency keys, no blind retry of side effects), the trust model (everything external is untrusted data; Rule of Two; architectural patterns against injection; sanitization is defense in depth only; authorization in code), boundaries and human approval, state, loops with stop conditions, critic, observability.
- **Agent `agent-evaluator`** (#21, opus) — DESIGN / RUN / AUDIT of a whole agent's evals; invariants inline.

### Changed
- `agent-architect`: product-agent mode with trust-boundary invariants and the evaluation handoff.
- `agent-engineering` scoped to Claude Code subagent teams; `prompt-evaluation` / `prompt-evaluator` scoped to one prompt or skill.
- `security-audit`: prompt-injection checklist rewritten on architecture (indirect injection via tool results, Rule of Two, authorization in code); `security-auditor` checks LLM and agent features.
- `prompt-engineer`: external content goes in separate data-marked messages.
- `using-subteams`: roster #21, catalog, §6.5 items 2 and 5 (product agents: agent-harness replaces agent-engineering for design, agent-evaluator owns proof, tie-break for prompt changes), Critical Rule 22 names the agent-evaluator regression run for a product agent with a suite. README, CHEATSHEET, CLAUDE.md snippet, `model-selection` updated.

## [1.52.0] - 2026-12-04

`database-design` learns live databases. Before, the skill covered schema modeling and SQLite pragmas but said nothing about migrating a table that is in use, and "test on a copy" had no method.

### Added
- **Changing a Live Database** section: PostgreSQL lock rules (`lock_timeout`, instant vs rewriting `ADD COLUMN`, `NOT VALID` + `VALIDATE`, `CREATE INDEX CONCURRENTLY` in its own file, unique constraint via `USING INDEX`), SQLite limits (single writer, what `ALTER TABLE` can and cannot do, the documented table rebuild, `user_version`), and for both: expand/contract across releases, batched resumable backfills, naming irreversible steps.
- **Prove It on a Scratch Database** section: apply migrations in runner order on a throwaway database (`postgres:16` container / temp `pg_ctl`; SQLite copy via `VACUUM INTO` over a read-only connection), test RLS as the application role, optional Squawk lint, never touch production or a server you did not start.
- Checklist and Red Flags entries for the above.
- SQLite rebuild safety spelled out after a reproduced data-loss case: with foreign keys on (better-sqlite3 default) `DROP TABLE` cascades into child tables while `foreign_key_check` still passes, and drops FTS sync triggers; a runner that wraps migrations in a transaction cannot host a rebuild -- escalate.

### Changed
- `VALIDATE CONSTRAINT` must run in a separate transaction, not just a separate statement; `SET LOCAL` is a no-op in non-transactional `CONCURRENTLY` files; `IF NOT EXISTS` is not a retry strategy for concurrent indexes. The migration template is labeled as shape-only.

Rules adapted from `database-architect` in davila7/claude-code-templates (MIT), rewrite of 2026-11-13.

## [1.51.0] - 2026-11-21

Several Claude Code instances, one repo: each in its own worktree, landed on `main` by one command that never lets an untested tree onto it. Decisions R1–R11 and residuals: [ADR-012](docs/adr/012-worktree-default-land.md); plan `docs/plans/active/2026-11-21-worktree-default-1.51.0.md`.

### Changed
- **BEHAVIOUR CHANGE: `CLAUDE_SUBTEAMS_MULTI_INSTANCE=1` now means worktree mode** in a git repo with a resolvable HEAD: each instance works in its own worktree (`claude -w <name> [--tmux]` or EnterWorktree), edits anything, and **claims are not required**. Before 1.51.0 `=1` meant claims. To keep the old behaviour exactly, set **`CLAUDE_SUBTEAMS_MULTI_INSTANCE=claims`**. Unset / `0` / `off` stays silent. Unborn HEAD, bare repo or a failing `git worktree list` under `=1` fall back to claims; outside git everything stays silent, as in 1.50. An unknown value is off, with a warning. One function decides the mode (`scripts/lib-mode.sh`, `mi_mode`); every hook and script that tested `= "1"` uses it.
- `skills/multi-instance` §7 is now the `subteams-land` reference (the old prose sequence stays as §7.5 for claims mode and as "what the command does"); §6 no longer says hooks-as-gates are out of scope; §1, §3, §4, §8 distinguish the two modes. `using-git-worktrees` (launch recipe, `--prune --dry-run`), `finishing-branch`, `orchestrator-briefing` (item 7), `using-subteams` §10, `templates/claudemd-snippet.md` and the `install.sh` snippet, README, CHEATSHEET updated to match.
- `scripts/worktree-setup.sh`: mirrors **nested** `node_modules` (every one next to a tracked `package.json`, not only the root) and runs the project's optional executable `.worktree-setup` hook last (builds gitignored artifacts the tests load; it is branch code — read it before running setup on a branch you did not write; a failing hook exits 3). Without this a fresh host-project worktree had 8 red test files (21 tests) by environment alone.
- `skills/code-review` checklist points at the test-weakening detector.

### Added
- **`subteams-land`** (`bin/`, `scripts/land.sh`): from your clean linked worktree — rebase onto the target in your worktree with no lock held (conflicts are resolved there by the branch owner) → test-weakening check → suites on the exact tree under `gate-lock`, contract and required suites taken from the **target**, existing receipts reused → merge commit (`Landed-by`, `Land-Tested-Tree`, `Land-Conflicts`, `Test-Change-Justified` trailers) → `merge --ff-only` under `commit-lock`. Main never sees an untested tree; no `reset --hard`; never removes a worktree. Retries when the target moves (budget 5, then exit 11). Exit codes: 0 · 10 conflict · 11 target busy · 12 suites red / nothing to check · 13 ff refused · 14 weakening unjustified · 15 agent receipts · 16 preflight · 75 gate-lock timeout. Flags `--into`, `--timeout`, `--justify`, `--prune --dry-run` (lists removable worktrees, removes nothing); default target `main` or `CLAUDE_SUBTEAMS_LAND_TARGET`.
- **`scripts/check-test-weakening.sh`**: finds deleted test files, added skip markers and suppressions, `|| true` on test/lint/tsc lines, fewer assertions, and any change of the test contract block; stable finding ids. `land` refuses with 14 unless `--justify "<reason>"` or a `Test-Change-Justified:` trailer.
- **`hooks/worktree-guard`** — the first blocking hook of the multi-instance subsystem (`PreToolUse` on `Edit|Write|MultiEdit|NotebookEdit`). Worktree mode, ≥2 live instances, a file that belongs to the MAIN checkout (longest-prefix match against `git worktree list`, not the session cwd): warned once, then denied with a hint to `claude -w` / EnterWorktree and `git stash push -- <files>`. Exempt: `CLAUDE_SUBTEAMS_MAIN_OWNER=1` (a service living in main — set it in the bot's environment BEFORE updating the plugin), git-ignored paths, `.git/`. Fails open on any error.
- SessionStart in worktree mode: tells a session in the main checkout with peers to move, and counts merged worktrees that can be pruned.
- `scripts/test-land.sh`, `scripts/test-mode.sh`, `scripts/test-worktree-setup.sh` and a `guard` section in `scripts/test-hooks.sh`; mutation runs prove the harness goes red on a broken `land`.

### Residual risks (not closed)
- A bot or human committing to `main` outside the locks costs a landing retries (budget 5, then exit 11). A commit in the window between the ref re-read and the ff makes `--ff-only` refuse: with no partial application in the main checkout `land` retries (20); if git already wrote files before refusing, `land` stops loudly (13) naming them and records `partial_ff` in the journal.
- Suites run in the caller's own worktree, not in a private checkout of the pinned commit (cost: a fresh host-project setup is ~18 s). gate-lock serialises landers and HEAD / tree cleanliness are re-checked before and after the suites, but another process writing into that worktree during the run is not prevented.
- An unchanged `git patch-id --verbatim` across the rebase reuses the branch's agent receipts (owner decision 21.11.2026); commits made outside the PreToolUse gate therefore land without test-engineer / ui-tester receipts.
- The merge commit is built with `commit-tree`: project git hooks (`pre-commit`, `commit-msg`) do not run on it. The PreToolUse commit gate is untouched (ADR-012 R6) and does not see `land`'s commits; `land` checks suites, contract and receipts itself.
- `worktree-guard` does not catch Bash writes (`sed -i`, `>`) or external editors.
- A test-weakening justification is self-declared; it is recorded, not judged.
- `land` is local: no push, no PR (BACKLOG).

## [1.50.2] - 2026-11-16

Test harness only — no hook, script or `bin/` change.

### Fixed
- `scripts/test-hooks.sh` section `corpus-nc` (no-contract parity with 1.49) gave 18 false FAILs outside a full clone: it read the 1.49 gate via `git show 080fb12:…`, but the installed plugin has no `.git` and the marketplace clone is shallow, so the baseline came out empty and answered 0 on every form. The baseline is now a fixture (`tests/fixtures/hooks-1.49/`, both files byte-identical to 080fb12); in a full clone the suite checks the fixture against 080fb12, and everywhere a negative control checks the baseline is live (the 1.49 gate denies unreviewed staged code). Found by a second instance running the suite from the plugin cache.

## [1.50.1] - 2026-11-15

Docs and skills only — places the 1.50 test flow (`using-subteams` §6.7) did not reach. No hook, script or `bin/` change.

### Fixed
- Raw test runs that leave no receipt under a test contract replaced by `subteams-tests run` / the §6.7 sequence: `multi-instance` §7.2 gate-lock example, `docs/CHEATSHEET.md`, `writing-plans` task template (commit step), `subagent-driven-dev` (final review, verification rules), `executing-plans` quality gate, `adversarial-testing` Step 5 (+ PASS / BLOCKER mapped to test-engineer's `pass` / `issues-found`; `blocked` only when tests could not run), `using-subteams` Lightweight pipeline (1.13.1).
- `INSTALL.md` and `llms-install.md` no longer carry a stale copy of the activation snippet — they point to `templates/claudemd-snippet.md`. Requirements added/updated there: Claude Code ≥ 2.1.284, jq mandatory under a test contract, Node/npm and Chrome (or `subteams-browser setup`) for the UI check.
- README: devils-advocate runs on Standard only for non-trivial logic; `cross-review` row and CHEATSHEET `/cross-review` mention the Gemini lane; hooks table adds `convention-preflight` and describes what `session-start` injects since 1.50; the "Cost" paragraph (and ADR-011) carries the measured acceptance figures instead of "not measured yet".
- CHEATSHEET: version, a `subteams-tests` / `subteams-browser` section, and the Codex effort note aligned with `cross-review` (the plugin forces no effort).
- BACKLOG: acceptance observations filed under the 1.50.0 follow-ups; the 1.50 plan's task checkboxes ticked; plan path in `tests/ui-pipeline/` comments → `docs/plans/completed/`; the 1.50.0 heading date corrected to its release day (15.11).

## [1.50.0] - 2026-11-15

Project tests and UI checks that actually run. Audit of 31 days of host-project sessions (13.11.2026): test-engineer and ui-tester never dispatched, the project's e2e suite never run. Decisions R1–R12 and residuals: [ADR-011](docs/adr/011-project-suites-and-ui-verification.md); plan `docs/plans/completed/2026-11-13-testing-ui-1.50.0.md`.

### Added
- **`subteams-tests`** (`bin/`, `scripts/discover-tests.sh`, `scripts/lib-testclass.sh`): finds the project's suites (package scripts with the lockfile's package manager, monorepo packages, Playwright/Cypress configs, pytest, Go, Cargo, Makefile), classifies changed files as UI / code / tests / docs, runs suites with a **receipt** — a git-tree snapshot of the content the run saw plus the real exit code (`run <suite>`, `run --all-auto`), reports what the commit gate will require (`status`), and drafts a contract (`--init-contract`).
- **`subteams-browser`** (`bin/`, `deps/agent-browser/`): agent-browser 0.43.0 for the live UI review, installed on first use from the plugin's lock file into `~/.cache/claude-subteams/agent-browser/`; system Chrome, or `subteams-browser setup`; a mandatory own `--session` before the command; an allowlist of commands and options; `screenshot` records a receipt.
- **Project test contract v1** — an optional block in `CLAUDE.md` (schema: `claudemd-engineering` §9). With it the commit gate blocks until the content the commit will record has green suite runs and, above the small-change threshold (cumulative drift of 10 lines / 2 files since the last agent check), a ui-tester / test-engineer receipt with evidence. Without it the gate warns the model and the user.
- `using-subteams` §6.7 "Project suites, tests & UI check" — the one description of the flow (ui-tester → test-engineer → final `--all-auto` → stage → `status` → commit); Standard step 7, Full steps 8/8b, §6.6, `verification-gate`, `finishing-branch`, `executing-plans` link to it. §11 item 5: the contract is offered once per project.
- `project-scaffold` Init Step 5 (a web project gets Playwright Test with `webServer` as part of the project; the contract is generated after the app and tests exist and committed alone) and Retrofit Step R5 (offer the contract). README "Project suites & UI verification"; ADR-011.
- Env switches: `CLAUDE_SUBTEAMS_SKIP_TEST_GATE` (user-only bypass), `CLAUDE_SUBTEAMS_NO_AUTO_INSTALL`, `CLAUDE_SUBTEAMS_AGENT_BROWSER`.

### Changed
- **ui-tester** rewritten as three moves: run the project's e2e suites through `subteams-tests`; review changed screens live at 320 and 1280 px through `subteams-browser` with mandatory screenshots; list non-blocking improvements. Starts the app only via the brief's URL or the contract's `app`; new e2e tests only inside an existing framework; first line `Status: pass | degraded | issues-found | blocked`.
- **test-engineer**: integration tests first-class across process / DB / HTTP boundaries; final runs through `subteams-tests run`; first line `Status: pass | issues-found | blocked`.
- `pre-commit-gate` takes the docs-class from `lib-testclass.sh` (shared with the test gate; the review gate keeps a local copy and works when the library fails to load); `subagent-rails` writes ui / te receipts on SubagentStop (SubagentStart / SubagentStop timeout 20 s).
- A missing Playwright MCP no longer means "skip the visual check" — it stays an optional preview (`using-subteams` §10, `design-to-code`, `brainstorming`).
- Stale text: `install.sh` snippet synced to `templates/claudemd-snippet.md`; the snippet no longer calls cross-model review a Standard default (1.49.0); host-project-specific hints removed from shared files; `finishing-branch` post-merge check is `subteams-tests run --all-auto`.
- `using-subteams` 1.13.0.

### Security
- agent-browser is installed with `npm ci --ignore-scripts` from a committed lock (sha512 for every platform package), checked by version before first use, and changed only by a plugin release. Chrome is the system one; Playwright's Chromium (needs `--no-sandbox`) is not used. `subteams-browser` passes only an allowlist of commands and of options in any position (global and per command; `--` ends option checks, so text starting with a dash goes after it: `fill '#f' -- --text`) — no `state save` / `state load`, `install`, `upgrade`, `close --all`, `session id`, `open --headers`, `open --enable …`, `--profile`, `--args`, `--state`, `--executable-path`. It drops every `AGENT_BROWSER_*` variable except `AGENT_BROWSER_EXECUTABLE_PATH` and points `AGENT_BROWSER_CONFIG` at a cached empty `{}`, so `~/.agent-browser/config.json` and `./agent-browser.json` are never loaded. Binary order: `CLAUDE_SUBTEAMS_AGENT_BROWSER` → cache → install → a 0.43.0 on PATH (with a note) — so the first call runs a network `npm ci` even when 0.43.0 is on PATH. Older cached versions are pruned; a failed install is remembered for 10 min (keyed to version + lockfile; `subteams-browser setup` retries).
- Under a contract the gate reads the contract from HEAD (HEAD^ for `--amend`); a contract change must be its own commit, judged on the commit tree. Suite commands come from the contract, never from the model's command line: extra arguments to `run` are refused, `subteams-tests run` with a changed environment on its line (`VAR=` / `env` prefix, `export` / `source` before it) is denied in every repository, and `run` drops `npm_config_*`, `NODE_OPTIONS`, `PYTEST_ADDOPTS`, `ENV`, `SHELLOPTS`, `BASHOPTS` (`BASH_ENV` is kept — residual).
- `subteams-tests` parses project files only with `jq`, skips files over 1 MB and symlinks leaving the repo, and executes nothing from the project except the suite `cmd` in `run`.

### Notes
- Requirements: `jq` (mandatory under a contract), git, Node/npm for the auto-install, system Chrome or `subteams-browser setup`, Claude Code ≥ 2.1.284.
- Not covered (ADR-011): commits outside the model's Bash, deliberate receipt forgery, the quality of an agent's check (only that it ran with evidence). `systemMessage` visibility from PreToolUse is unverified; `additionalContext` is the primary channel.
- Commit gate under a contract (`hooks/lib-commitscan.sh`, ADR-011 R12): only the allowed shape `[cd /abs &&] [git add <literal paths> &&] git commit [-a] [-m '…' | -F - <<'EOF'] [-- <paths>]`, followed only by read-only actions, commands joined only by `;`, `&&` or a newline; for it the tree the gate checks is the tree git will record (computed on a temp index; `-o`, `-i`, `--pathspec-from-file` too). Anything else is denied with a hint how to write the commit: a pipe into the commit (`cat <<EOF | git commit -F -`), `$(…)` / backticks outside single quotes (except the `$(cat <<'EOF' … EOF)` message and `$(git rev-parse --show-toplevel)`), `||`, `&`, subshells, `<<<`, `<>`, a commit inside `xargs` / `bash -c` / `eval`, `-c` keys other than `user.name` / `user.email` / `commit.gpgsign` / `core.quotepath` / `color.*`, `PATH=`, `GIT_CONFIG*`, `GIT_EXEC_PATH`, `--exec-path`, `--config-env`, index / git-dir overrides, `-p` / `--interactive`, `add -p/-i/-e`, output redirected into the repo, glob commit paths, several commits, a pathspec matching nothing, a commit spelled through quoting (`git com''mit`) in a contracted cwd; the commit's output may be piped only into `tail` / `head` / `cat` / `grep` / `wc` / `sort` / `uniq` / `less` / `more` / `column`. No longer denied (false denials fixed): a single-quoted `-m` with backticks or `$(`, a heredoc message with any quotes, `cat<<` without a space, `subteams-tests status && git commit` (only `run` must stand alone), read-only git before the commit (`stash list|show`, listing `branch` / `remote [-v]`, `config --get*` / `--list`), `:(literal)` and `--literal-pathspecs`, attached `-C/abs`, `cd -P`. Commit target: a literal path, `VAR=literal` set earlier on the line, or `$(git rev-parse --show-toplevel)` (= the cwd repo); anything else falls back to the cwd repo — denied ("use a literal path") only if that repo has a contract, else allowed with a warning; commits into several repositories on one line are denied if any of them has a contract.
- A merge / cherry-pick / revert / rebase in progress → the test gate only warns — only when the operation's marker passes validation: `MERGE_HEAD` / `CHERRY_PICK_HEAD` must name a commit not reachable from HEAD, `REVERT_HEAD` an ancestor of HEAD other than HEAD; `rebase-*` needs a detached HEAD, a `head-name` naming an existing ref (or `detached HEAD`) and a commit in `onto`. Amending other files into the contract-introducing commit is denied. Files untracked when a receipt was taken no longer void it; a suite receipt is `dirty` only when a tracked file changed during the run (named, with a `.gitignore` hint). A tracked file with changes outside the commit (staged or unstaged) is named in the deny ("add it to this commit, or revert/finish that edit, then re-run") — except, in a shared working tree, a file claimed by another live instance: a warning (owner decision 14.11.2026; `status` needs `CLAUDE_SUBTEAMS_INSTANCE_ID` to know its own claims). Checks read the newest 200 receipts per type (`status` and the deny say how many were skipped). The review gate now sees `--pathspec-from-file` (a 1.49 gap). Untracked files over 10 MB are named (deny text, `status.large_untracked`); a suite that failed earlier on the same content gets a flaky warning (`flaky: true` in `status`).
- Agent receipts: the base is the candidate with the minimal drift among the newest 30, bound to history (a receipt whose `head` is not an ancestor of HEAD counts only at drift 0 — a message-only amend or a rebase keeps the check; anchors carry `commit`, which must be an ancestor); an `issues-found` receipt shadows a pass only with smaller drift (or equal and newer). A receipt goes into every repository store where the agent left evidence (max 5; another repository than the session's only if the agent's transcript names its absolute root; global index `_recent.log`). The status line is read tolerantly (markdown, `Status`/`Статус` in any case) but must be one word; a copied `pass | …` template or no status → a `rejected` receipt the deny names.
- Without a contract only the default test command (`npm test`, `pytest`, `go test`, `cargo test`) is `auto`; other discovered suites go to `recommend.suggest`, and a script that runs a build (`build` as a whole word, any case) is never auto. Discovery is cached per HEAD tree + contract + script version. A relative `XDG_CACHE_HOME` is ignored everywhere. A `ui_globs` file with a script extension and no `code_globs` counts as UI and code. The `none` marker silences the test gate.
- **Round 4 hardening** (commit gate under a contract):
  - Shell keywords (`if` / `then` / … / `[[` / `test`) and a conditional `cd` / `pushd` are denied (round 5: allowed inside the commit's `&&` chain); a conditional `git add` / `git rm` must be in the same `&&` chain as the commit.
  - `env` options other than `NAME=value` and `-u` are denied (`-S` / `--split-string` was listed here but still passed — round 5 closed the full spellings, round 6 the abbreviations); `env -C` / `--chdir` is resolved as a `cd`. `HOME=`, `XDG_CONFIG_HOME=` and `GIT_ICASE` / `GLOB` / `NOGLOB` / `LITERAL_PATHSPECS` are denied like `GIT_CONFIG_*`.
  - Quoted glob paths go to git verbatim and are replayed exactly as git matches them (`git add 'src/app/[id]/page.tsx'` matches the file and its glob neighbours); `:(literal)` and `--literal-pathspecs` are replayed; `git rm -n` is a no-op; the review gate reads `--pathspec-file-nul`.
  - A `dirty` receipt whose `dirty_paths` are all outside the commit and claimed by another live instance is not dirty (`foreign_paths` + a warning); otherwise dirty receipts no longer count as test-engineer evidence.
  - The agent status is taken only from the final assistant output. A `pre<script>` that runs a build (`pretest: npm run build`) keeps `test` from running automatically.
  - In-progress markers are validated (`REVERT_HEAD` and `rebase-*` too); deliberate forgery remains a residual.
- **Round 5 hardening** (commit gate):
  - A commit whose command word comes from a variable set to a literal earlier on the same line is expanded and gated like a direct one: `C=/abs/coord.sh; bash $C commit-lock -- git commit …`, `"$C" commit-lock …`, `W=flock; $W f git commit …`. Under a contract denied: a command word in a variable that is unknown or holds several words, with `commit` in the statement or the value; unquoted `git … commit` words among the arguments of a command the gate cannot model (`./wrap.sh git commit`, `find -exec git commit`, `watch`, `parallel`, an unresolved `$C commit-lock --` — for commit-lock the deny says to write coord.sh with a literal path or set `C=/abs/coord.sh` earlier on the line); a commit pathspec `-- $F` ("name the files literally"). A quoted multi-word string is prose and ignored; separately quoted words (`"git" 'commit'`) count. New contract-only denials as a result: unquoted `ssh host git commit …` and `grep git commit file` — the gate cannot prove they are not a commit.
  - The 1.49 review gate had the same blind spot (a variable-wrapped commit passed it with the code unreviewed). It now sees such commits and checks their repository, `-a` and pathspecs (`--pathspec-from-file` or a `$F` pathspec → all changed files) — only while `hooks/lib-commitscan.sh` loads and `CLAUDE_SUBTEAMS_SKIP_TEST_GATE` is not set.
  - The normalized (de-obfuscated) text counts only when the raw parse shows obfuscation: a quoted / escaped command word or git subcommand (`"g"it`, `$'\x67it'`, `git $'\x63ommit'`), or a command substitution / backticks. Quoted prose mentioning `git commit` / `subteams-tests run` (`echo`, `printf`, `gh … --body`, `git log --grep`, `tmux send-keys`, `ssh host '…'`, `docker exec … sh -c '…'`) is no longer denied (a round-4 false denial).
  - `git commit --dry-run` / `-h` / `--help` are not routed to the test gate. `env -S` / `-S…` / `--split-string[=…]` on a line with a commit is denied under a contract (round 4 claimed it; probes showed it still passed; abbreviations closed in round 6).
  - In-progress markers: `REVERT_HEAD` must name an ancestor of HEAD that is not HEAD — a real revert undoes an earlier commit; round 4 treated real conflicted reverts as forged. `rebase-*` also accepts `head-name` = `detached HEAD` (a rebase started on a detached HEAD).
  - A conditional `cd` / `pushd` in the commit's own `&&` chain is allowed (`git status && cd /abs && git commit`); outside that chain it stays denied. `git checkout -b <new>` / `git switch -c|--create <new>` with no start point and no other option is allowed before the commit (a new branch at HEAD changes neither index nor tree); `-B`, `-C`, `--orphan`, `-t` / `--track` or a start point → "run it separately".
  - The deny says "`<file>` has changes that are not in this commit (staged or unstaged)". Without a contract, a commit line the gate cannot model (a pipe before the commit, …) still gets the no-contract warning, evaluated on the staged index or, with nothing staged, the working tree ("Commit line not modelled — checked the working tree instead").
  - `>|` is read as a redirect (`2>| f git commit` is modelled); a dangling symlink as a redirect target is judged lexically by its link text.
  - `subagent-rails`: the status comes from the agent's final assistant turn — its `SubagentHandback` message if that has a parsable status, else that turn's text (text `Status: pass` plus a handback "done" in one turn passes); an empty final handback is `rejected` as "empty or missing final answer". (As shipped in round 5 this read only the last transcript line and missed the text — fixed in round 6.)
  - New residuals: without a contract, a wrapper the gate cannot resolve (`./wrap.sh git commit`, `$C …` with `C` unknown) stays invisible to both gates — 1.49 behaviour, kept on purpose because changing it alters every project without a contract; kept by owner decision 15.11.2026. The review gate's view of wrapped commits is off while `CLAUDE_SUBTEAMS_SKIP_TEST_GATE=1`.
- **Round 6 hardening** (commit gate; closure review of round 5 found two regressions and four claims that did not hold):
  - `--no-dry-run` after `--dry-run` cancels it (the last one wins, as in git; `--no-dr` and other abbreviations too) in both gates (the review gate also in projects without a contract) — round 5 let `git commit --dry-run --no-dry-run -m x` through, and git commits it. `-h` / `--help` still mean "no commit" wherever they stand.
  - Under a contract, a `git add` the review gate cannot read (`G=git; $G add -A && git commit`, `bash $C commit-lock -- git add -A && …`) widens the review file set to the working tree — round 5 committed such lines unreviewed.
  - `.` / `source` with arguments is checked like any wrapper (`. coord.sh commit-lock -- git commit`, `source ./wrap.sh git commit` — round 5 claimed this form and missed it). Every unique prefix of `env --split-string` / `--chdir` / `--unset` is read as the full option (`--split=`, `--sp=`, `--s=`); short clusters such as `-iS'…'` too.
  - `CDPATH` set on the line or in the environment plus a bare relative `cd x` is denied under a contract ("write `cd ./x` or an absolute path") — round 5's same-chain `cd` let CDPATH move the commit into an unchecked repository.
  - `--attr-source` and `--shallow-file` are git global options with a separate argument for both gates (`./wrap.sh git --attr-source HEAD commit` passed; the review gate missed `git --attr-source X commit` in every repository).
  - `find` arguments count only from `-exec` / `-execdir` / `-ok` / `-okdir` (or a word with `$`, backticks, braces or glob characters) on, and only for the real `find` (`find`, `/usr/bin/find`, `/bin/find`; a project script named `find` is a wrapper) — `find . -name git -o -name commit` is no longer denied.
  - `subagent-rails`: the final turn is the trailing run of transcript lines with one `message.id`, read from its last text and last handback — the CLI writes one line per content block, so round 5 read only the handback line and rejected a valid `Status:` from the text line.
- Residuals (ADR-011, full list there; the gate keeps a drifting model honest, it is not a boundary against a deliberate adversary): git aliases, plumbing (`commit-tree`, `update-ref`, `merge`, `rebase --exec`, …), `PATH` shims and scripts; project / repo-config hooks (husky, lint-staged, `core.hooksPath`, fsmonitor) can change the tree after the gate; an unresolvable target from a cwd without a contract; forged in-progress markers; indirect execution (a shell fed by a heredoc, `python -c`, a commit inside a quoted string handed to a command the gate does not model; without a contract also an unresolvable wrapper or `$VAR` as the command); `BASH_ENV`; the discovery cache misses gitignored inputs; browser sessions started outside the wrapper, `file://`, direct agent-browser calls, proxies.

## [1.49.0] - 2026-10-30

Fixes from the 29.10.2026 plugin audit (six lanes: Anthropic practice research, prompts/context, October session logs, hook engineering, Codex, Gemini). Operator decisions (оператор, 30.10.2026): fix the hook bugs; take the GPT and Gemini lanes out of the Standard default; keep the Focused tier, the Stop-hook verbatim repeat and the `using-subteams` size as they are for now (filed in BACKLOG).

### Changed
- **Cross-model review is no longer a Standard-pipeline default.** GPT critics and the Gemini lane run on the Full pipeline (Step 6, Step 3 plan defense), on a cross-review trigger on any pipeline — security boundary, money, breaking/public contract, data schema, destructive migration (`cross-review` §1 item 3, a narrower list than the §6 artifact risk-triggers) — and on explicit request. A triggered cross-review runs the full §3.1 set. Standard keeps code-reviewer for any logic change and devils-advocate for non-trivial logic. October logs: GPT/Gemini on Standard took 13–23% of reviewer time with little evidence of value on small changes. `using-subteams` 1.12.0 (roster #13/#14/#18, cross-model note, Standard step 5), `cross-review` §1 items 3–9 and §3, `gemini-code-reviewer`, README.

### Fixed
- **Review gate counted a review the moment a reviewer was spawned.** The marker is now written on `SubagentStop`, not `SubagentStart` (`hooks/subagent-rails`, new `SubagentStop` entry in hooks.json). Live probe on CLI 2.1.312: `SubagentStop` carries the parent `session_id` and `agent_type` but no `last_assistant_message` (present in the SDK types) — absent field trusts the event, a blank one writes no marker.
- **Review gate missed the usual commit forms.** It read the index before the command ran, so `git add -A && git commit`, `git commit -am`, `git commit <path>` and wrappers (`git -c`, `env git`, `bash -c`, subshells, `timeout`, `flock`, `xargs`) passed with code unreviewed. New `hooks/lib-gitcmd.sh` tokenizes the command (quotes, `$'…'`, heredoc bodies skipped, wrappers stripped incl. `coord.sh commit-lock|gate-lock -- …`, `<<` inside `$((…))` read as a shift, nested `bash -c`/`eval` up to depth 4) and the gate checks every commit in the line against the index plus whatever the command itself stages. The file set only ever grows; an unreliable parse (unclosed quote, heredoc without terminator, tokenizer failure, depth exceeded) falls back to the pre-1.49 regex and target extraction (`cd X` / `git -C X`) with the index, widened to the whole tree when the parsed prefix stages files or the commit has `-a`. `git commit-tree`, `--dry-run`, `-h` and `git commit` inside echoed text no longer trigger. Paths with non-ASCII names are read with `core.quotePath=false` (a Cyrillic `.md` was blocked as code).
- **Block reasons never reached the model.** `pre-commit-gate` and `convention-preflight` wrote the reason to stdout on exit 2; the CLI shows only stderr ("No stderr output"). Reasons now go to stderr, and the review-gate text tells the model what it can do (run code-reviewer; the skip variable is the user's to set).
- **Hook timeouts were written as milliseconds**; the contract is seconds (30000 = 8 h 20 min). Now 5–60 s. The review check runs before tsc/mypy/go build, which are wrapped in `timeout 45` when available, so a slow compile can no longer kill the hook before the review check.
- **`user-prompt-check` never fired**: it read `.user_prompt` (the field is `prompt`) and, being async, printed plain text that is not delivered. Now reads `.prompt` (fallback `.user_prompt`), runs sync, answers with JSON `additionalContext`; the multi-instance heartbeat runs in the background.
- **`pre-push-check` and `post-edit-check` warnings were never delivered** (PreToolUse stdout on exit 0 and async plain text go to the debug log). Both now answer with JSON `additionalContext`. `pre-push-check` no longer fires on branch names like `fix-main-bug` and now catches `+main` force refspecs.

### Added
- `scripts/test-hooks.sh` — regression suite for the hooks (temp git repos, isolated cache, stdin JSON; `HOOKS_DIR=` runs it against another copy for a negative control): 109 checks. Negative controls: against 1.48.1 hooks 44 of the first 64 checks fail; against the first draft of this fix 24 of 95; against the second draft 12 of 109.

### Review
- code-reviewer: request-changes on the first draft (tokenizer failed open on the standard heredoc commit, unclosed quotes, chained commits, >128 KiB commands; timeout could kill the review check) — all fixed; re-review approve-with-fixes found two narrow regressions (`$((1<<2))` taken for a heredoc, fallback losing the `cd`/`-C` target) and the invisible `coord.sh commit-lock` form — fixed with tests; residuals in BACKLOG. prompt-evaluator `fix-first` on the cross-model scope text (trigger list collided with §6 risk-triggers, roster #13/#14, pair vs full set) — applied.
- Live E2E: `claude -p --plugin-dir` in a temp repo — `git add -A && git commit` blocked with the reason visible to the model; after code-reviewer finished, the same commit passed; a Cyrillic `.md` commit next to a dirty `.ts` passed without review.

## [1.48.1] - 2026-10-29

### Changed
- **`devils-advocate` gets Bash** (operator decision, 29.10.2026) — to see the diff itself and check its own concerns instead of relying on the brief. Look and check only: git read commands, a test command the brief names (its caches/temp files/test DB allowed), one read-only probe per concern. No edits, builds, migrations, installs, restarts, non-test DB writes, external calls or git state changes (`add`/`commit`/`stash`/`checkout`/`switch`/`reset`/`clean`); unsure whether a command writes → don't run it, list the check under Questions. A failing check is reported with command and output, not debugged. Concerns carry `evidence: command + result, or UNVERIFIED`. Same `### Secrets` block as code-reviewer. Same tool set as code-reviewer and security-auditor; `using-subteams` roster row updated (1.11.1).

### Review
- prompt-evaluator `fix-first` (borderline commands, debugging drift, evidence wording, secrets block) — all applied. Static evaluation only. GPT/Gemini lanes unavailable.

## [1.48.0] - 2026-10-29

Fixes from the 28.10.2026 audit of the plugin on the host-project project (17 sessions, 184 subagent calls), re-checked 29.10 against 1.47.0 and two live sessions. Operator decisions (оператор, 29.10.2026) set the scope: cross-model lanes, the Stop-hook reminder and the rails pointer stay as they are; no new skills or gates.

### Added
- **`coord.sh help`** (also `-h`, `--help`, no command): usage printed from the script header — works before the opt-in gate and outside a git repo. The old `sed -n '2,64p'` range had already dropped the last command.
- **`coord.sh status [--id ID]`**: roster + claims + your unread count. Never clears the inbox (counts via `recv --count`); reaps dead instances like `roster`. `status` was the most frequent guessed command.
- Unknown commands print a "did you mean" hint for the measured mistakes (`list`, `inbox`, `unlock`, `lock`, `whoami`) and the command list.

### Fixed
- `commit-lock --id X -- CMD` ran `--id` as the command and committed nothing; a leading option other than `--` is now rejected (exit 2). `commit-lock CMD` without `--` still works.
- A flag given last without its value (`--id`, `--to`, `--from`) aborted with `unbound variable`; now a message and exit 2 (claim, release, send, recv, status).
- `send` with an unquoted message kept only the last word — words are joined; `--` before the message is understood.
- `release`/`recv` without `--id` exited 2 silently; `claims` on an empty ledger printed nothing — both now say what happened.

### Changed
- **`using-subteams` 1.11.0 — pressure wording removed, content kept.** Caps MUST/NEVER/ALWAYS, `<HARD-GATE>`, "No exceptions", "non-negotiable", "process failure", STOP/SILENT/"Do NOT" became plain imperatives; every rule, number, date and the Critical Rules 1–27 numbering are unchanged, nothing moved to other files (operator: "можно что-то упустить"). Current Claude models over-trigger on aggressive emphasis (Anthropic prompting guidance). Scope/contrast caps (ONLY, NOT apply, PRIMARY, IN PARALLEL) kept — they limit triggering.
- Section 5 "The 1% Rule" → "The Relevance Rule": invoke a skill when its description matches the task or a part of it; when unsure, load it. Same direction of error, without the pressure framing.
- **`developer`**: no commit unless the brief explicitly asks (the orchestrator reviews and commits); runs the tests covering the changed area, the orchestrator runs the full suite. "If unsure — ask" (impossible for a background subagent) became: finish what does not depend on the answer, no irreversible step on the open point, answer-changing questions under `### Questions`, reversible assumptions under the new `### Assumptions`. Model unchanged.
- **Secrets rule** in `developer`, `code-reviewer`, `security-auditor`: secret files (`.env`, `.env.local`, key files, token stores) are never opened or printed; templates (`.env.example`) and credential-handling code are ordinary files; found secrets reported file:line + type, value masked; a tracked `.env` is reported as leaked content without printing values. Driver: auto-mode "Credential Exploration" denials of these three agents in real sessions. `security-auditor` step 3 previously told it to scan environment files.

### Review
- coord.sh: code-reviewer (1 important, 8 minor — fixed except: other commands stay silent without opt-in, deliberately — hooks call them).
- Prompts: prompt-engineer authored the tone pass; prompt-evaluator `fix-first` (4 important, 7 minor) — applied. Static evaluation only; no headless A/B of skill trigger rates yet.
- GPT lane unavailable (Codex refresh token revoked); Gemini lane unavailable (`agy` not installed).

## [1.47.0] - 2026-10-28

### Fixed
- All three Gemini lanes (`review.sh`, `design-critic.sh`, `frontend.sh`, plus the `gemini-*` agents) died at once after the agy 1.4.9 update: `scripts/gemini/agy-run.sh` mapped `-m pro` to the hardcoded label "Gemini 3.1 Pro (High)", which no longer exists, so every call failed in ~5 s with `error: invalid model selection (--model "Gemini 3.1 Pro (High)" --effort ""): model … is not recognized`. Pipelines read that as "Gemini lane unavailable" and silently dropped the third review model. Measured 28.10.2026; verified the fix by running `agy-run.sh -m pro` live against agy 1.4.9 (stderr `model="Gemini 3.8 Flash (High)" [verified]`, reply received).

### Changed
- `agy-run.sh -m pro` now means "strongest available Gemini, auto-detected" from `agy models` (which now prints TWO tab-separated columns, slug and display label — the old "prints slugs only" notes were outdated). Selection among `Gemini …` labels: tier first, taken from the whole name between the version and the trailing `(Effort)` — exactly "Pro" > exactly "Flash" > any other name (so "Flash Lite", "Flash-Lite", "Flash Image" and "Pro Deep Think" all rank below plain Flash/Pro, and a returning Pro wins again) — then highest version (`sort -V`, so 3.10 beats 3.2), then effort High > Medium > Low > no suffix, then shorter name; full ties are broken by the label text so the result does not depend on listing order. A trailing CR in the label (CRLF output) is stripped before parsing.
- Override: env `GEMINI_PRO_MODEL=<exact display label>` short-circuits detection.
- Detection failure (no `Gemini …` label parsed) no longer hard-fails: the run proceeds without `--model` (settings default) and prints `agy-run: DEGRADED — не удалось автоопределить сильнейшую Gemini, работаю на дефолте settings.json` to stderr so the caller reports degradation.
- New `-r` flag: resolve-only, prints the label `-m pro` would use (empty + exit 3 on detection failure) and exits without a prompt; it ignores `-m/-j/-o` and must precede any positional prompt file. `gemini-code-reviewer` and `gemini-design-critic` call it instead of hardcoding a label (their env overrides `CROSS_REVIEW_GEMINI_MODEL` / `GEMINI_DESIGN_CRITIC_MODEL` still win; empty result → run without `--model` and flag `DEGRADED`, with the reason told apart by the `-r` exit code: 3 auto-detect failed, 127 / unset `CLAUDE_PLUGIN_ROOT` resolver script unavailable, other agent probe failed). `gemini-analyst` builds `--model` via the same empty-safe `MODEL_ARGS` pattern instead of passing `--model ""`.
- Removed every hardcoded "Gemini 3.1 Pro (High)" / "Gemini 3.5 Flash (Medium)" pin from `gemini-analyst`, `gemini-frontend`, `cross-review`, `design-qa`, `using-subteams`, README; `gemini-analyst` now names `agy models` (label column) as the authoritative label source and points at `settings.json` for the default instead of pinning a version.
- New regression test `scripts/gemini/test-agy-run.sh` (stub `agy` first on PATH, child bash under `env -u BASH_ENV`): real listing → Flash (High); Pro beats a newer Flash; 3.10 beats 3.2/3.1; slug-only listing → empty + exit 3; `GEMINI_PRO_MODEL` override; tie cases (Flash vs Flash Lite / Flash-Lite / Flash Image, Pro vs Pro Deep Think, both listing orders); CRLF listing; full `-m pro` run with a slug-only listing shows no `--model` in argv and the DEGRADED line. Negative control: against the first-draft resolver (tier read from one word only) the tie and CRLF cases fail (9 FAIL), against the fixed one all 18 checks pass.

## [1.46.0] - 2026-10-06

### Fixed
- `cross-review` + both GPT critics: every `codex exec` call now ends with `< /dev/null`. Without the redirect Codex blocks forever on `Reading additional input from stdin...` whenever the caller leaves stdin open with no EOF — which is exactly how an agent's Bash tool launches it. The failure is silent: no error, no output, the lane simply never returns, so it reads as a slow model rather than a hang. Measured 06.10.2026 on codex-cli 0.147.0: one cross-review lane burned ~50 minutes before diagnosis; the retry with the redirect completed normally. Verified in both directions against a real `codex` (exit 124 with stdin held open, exit 0 with the redirect) and against all six call sites with an argv-logging stub — argv is byte-identical, `RC=$?` still captures Codex's own exit code, and the `cross-review-unavailable` degradation path is untouched.

### Added
- The invariant now lives on the skill's enforcement surfaces, not only in prose: a Red Flags row and Critical Rule 10. A hang is worse than a crash here — a crashed lane reports `cross-review-unavailable` and the pipeline moves on, a hung one eats the whole review budget — so §6.1's availability contract gained the "hangs without returning" state, which it previously did not describe.
- Explicit scope fence on the redirect: it applies to `codex` ONLY. The Gemini lane is the mirror image — `scripts/gemini/agy-run.sh` reads the prompt FROM stdin (`PROMPT=$(cat)`), so `agy-run.sh < /dev/null` exits 2 with an empty-prompt error. A rule generalized to "always redirect stdin" would kill the third review lane outright. Two further caveats recorded: `codex exec review` documents `-` as "read prompt from stdin" (never combine it with the redirect), and the redirect closes the known hang trigger rather than the class — wrap the call in `timeout` when a hard ceiling is needed, as the sibling Gemini script already does.

## [1.45.0] - 2026-08-28

### Added
- `using-subteams` §1.1 "Document artifacts: budget the size before you delegate" — three rules for document deliverables: size budget fixed before any writer is dispatched and carried verbatim in every brief; compression by subagent forbidden (rewrite in one pass instead); one writer per deliverable file, parallel writers only for parts that never merge. Scope is strict — code, tests, config and internal process artifacts (plans, ADRs, briefs) are excluded.
- Critical Rules 25-27 restate the three as checkable violations: a budget you cannot quote was never set; a brief containing "shorten/compress/trim" is itself the violation; two agents holding one document path is the violation, checked on the dispatch list rather than the diff.
- Two Red Flags rows ("I'll have a subagent shorten it", "Five writers will finish this document faster").
- `parallel-dispatch` — "Do not use when" gains the stitched-document case.

### Changed
- `using-subteams` description and Section 3 now route document deliverables into the skill. Previously "write me a spec" classified as non-development ("Plugin stays SILENT"), so the skill never loaded on the very task class these rules govern.

### Context
Measured on a 2026-08-28 requirements run: five parallel writers plus stitching plus two compression passes burned ~2.8M subagent tokens and exhausted the session limit twice; roughly 1.8M of that was producing excess and then removing it. The independent review in the same run cost 231K and surfaced schema defects that would otherwise have shipped — review is not the expensive part, unbudgeted volume is. Rule 26 deliberately carves out review, fact-check and defect fixes so the correction does not overshoot into "subagents are expensive, do it all yourself".

## [1.44.0] - 2026-08-02

### Added
- `context-gaps` — noticing that context is missing and fetching from the source that owns it: gap classification (shared past / code / outside world), calibration against false positives, "similar-by-words is not one fact", "an empty result is not proof of absence". Measured 10/10 correct routing decisions on a headless eval, including "never web-search the user's own past" and "an installed dependency is CODE".
- `delivering-to-user` — the recipient pass before an expensive delivery: what the pass checks, the raw-output exception (handing over untouched is allowed; agreeing not to read it never is), the boundary against verification and independent review, progress signalling.

### Changed
- `templates/claudemd-snippet.md` — two rules added as always-on text rather than a skill invocation: the user's past is never searched on the web, and an already-installed library is CODE. Both are lost if left behind a skill trigger.

### Notes
- Message-shape rules deliberately do NOT live in a skill. Measured: a skill carrying them fired on 2 of 5 human-facing deliveries and was not reproducible on identical input — the platform does not invoke a skill for what the model already does unaided. They belong in the instance's own system prompt; the skill carries depth, not reflex.

## [1.43.0] - 2026-07-31

### Added
- **`scripts/worktree-setup.sh` — prepares a linked worktree without duplicating `node_modules` (design doc §4, оператор 30.07.2026).** Symlinks the main checkout's `node_modules` instead of installing a second copy: on the consumer repo that tree is 960 MB with a native `better-sqlite3` binding, so a per-worktree install is both wasteful and ABI-fragile. Verified live — the native addon loads and `tsc` compiles through the symlink (Node v22.22.0, `process.versions.modules=127`). Guards around it: refuses to run on the main checkout; normalizes the target to the worktree ROOT (running it from a subdirectory used to drop the symlink in that subdirectory, leaving the root broken in a way that looks nothing like a setup mistake); blocks linking when a `.nvmrc` pins a Node version `nvm use` cannot switch to; deletes inherited `*.tsbuildinfo` (stale across branches); recognises a bare parent repo; `unset`s `GIT_DIR`/`GIT_WORK_TREE`/`GIT_INDEX_FILE` (`git -C` does not override them — this project has been bitten before). Never installs anything for Rust/Python/Go — it only names the manifests it found.
- **Merge Protocol — `multi-instance` §7.** The sequence for landing a worktree branch on `main`: rebase in your own worktree (conflicts surface with NO lock held) → gate under `gate-lock` → merge under `commit-lock` **from the main checkout, with a branch assert** → release claims → restart from the main checkout. Closes the gap where `gate-lock` existed since 1.42.0 but nothing ever told anyone to wrap a gate in it. `finishing-branch` routes its test and merge steps here when more than one instance is live.
- **`using-git-worktrees` rewritten for the native mechanism**: `.claude/worktrees/` directory convention, `.worktreeinclude` for carrying `.env`, shared-`node_modules` setup via the helper, a "what a worktree does NOT isolate" section (shared deps, runtime DB, secrets, live skills/hooks, build cache), and a teardown procedure for locked worktrees.

### Fixed (found by review — Claude code-reviewer, prompt-evaluator, Gemini/agy)
- **CRITICAL: `worktree-setup.sh` symlinked a FOREIGN project's `node_modules`.** The main worktree path came from `git worktree list --porcelain | awk '{print $2}'`, which truncates at the first space. Reproduced: main checkout at `…/dev repo` with an unrelated `…/dev` beside it → the worktree got the wrong project's dependencies, exit 0, no warning, and the script's own safety message then named the wrong directory as the one to `npm install` in. Now parsed with `-z` + `sed -n 's/^worktree //p'`. (Git's docs recommend `-z` for exactly this reason.)
- **BLOCKER: the skill pointed at a path that does not exist.** `$(git rev-parse --show-toplevel)/scripts/worktree-setup.sh` resolves inside the *consumer* repo; the script ships in the plugin. Following the skill verbatim gave `rc=127` — and an agent that improvises past a missing helper reaches for `npm install`, which is precisely the shared-tree mutation the step exists to prevent. Now resolved via `${CLAUDE_PLUGIN_ROOT}` **with a cache-glob fallback** (that variable is set for hooks but verified UNSET in an agent's Bash tool) **and a hard stop** if both fail.
- **MAJOR: merging from a worktree reported success while doing nothing.** §7.3 said "run this from the main checkout" without giving a `cd` or a way to find it; run as printed from a worktree, `git merge` prints `Already up to date.` and exits **0** — nothing lands, nothing signals failure, and the agent proceeds to release claims and restart. The block is now self-contained and asserts the main checkout is on `main` before merging.
- **MAJOR: `.worktreeinclude` was documented as unconditional.** It is a Claude Code feature, not a git one: verified in one repo with one `.worktreeinclude` — `claude -w` copies `.env`, plain `git worktree add` copies nothing. An agent on the manual path believed secrets were handled.
- **MAJOR: `finishing-branch` blessed two commands that fail in the worktree world** — `git worktree remove` (native worktrees are LOCKED, and the lock outlives the session) and `git checkout <base>` from a worktree (`already used by worktree`). Both now route to the teardown procedure.
- **`--full-setup` removed entirely.** Its non-Node branches were the last ambient-mutation vector in the file: with both `requirements.txt` and `pyproject.toml` present it ran `pip install -r` AND `poetry install` back-to-back into whatever interpreter was on `PATH`, and `pip install -e .` repoints a shared environment's package at the worktree — the same class of bug as the shared `node_modules`, one ecosystem over.
- **The ABI guard could not fire in the case it was written for.** `nvm use "$(cat .nvmrc)" || true` swallowed the failure, so a worktree pinning an uninstalled Node version fell back to the ambient one, both sides reported the same ABI, and the symlink was created silently. `nvm use` failure is now a distinct state that blocks linking; an undeterminable ABI warns out loud instead of passing mutely.
- The "2–3 instances" cap contradiction survived in `using-subteams` (the meta-skill, loaded far more often than `multi-instance`) and in `coord.sh`'s header prose — both now say 5. Also fixed: an invalid `4b.` list marker that collapsed two protocol rules into one, `release --id "$YOUR_ID"` in a copy-pasteable block (an undefined variable makes it exit 2 silently), an over-promise that exit 75 unambiguously means "lock busy", and ~35 lines of duplicated prose across the two skills.

## [1.42.0] - 2026-07-31

### Added
- **`gate-lock` — serialized heavy gates (design doc §5.2/§7, оператор 30.07.2026).** `coord.sh gate-lock [--timeout N] -- CMD...` runs CMD under a lock SEPARATE from commit-lock: a gate (tsc+vitest+canary boot against a DB copy) takes minutes while a commit takes milliseconds, so sharing one lock would queue every fast commit behind a long gate. On a 6 vCPU / 12 GB host, 4-5 concurrent gates do not fit — this is the mechanism that makes scaling past 2-3 instances safe. No `--timeout` = wait forever (a queue is expected, a spurious timeout would fail a healthy gate); `--timeout N` exits **75** if the lock isn't acquired. CMD's own exit code always passes through. **Lock ordering is a hard rule: gate-lock ALWAYS outside commit-lock, never the reverse** — the reverse order is a reproducible ABBA deadlock (found by the native reviewer), and shell cannot enforce it, so it is documented at both call sites and in the skill.
- **`count` — machine-readable live-instance count.** Reaps, then prints exactly one number on stdout. Added because a consumer (host-project's `pre-commit` branch-guard) was parsing `roster` output with a regex — any change to the human-readable format would have silently disabled the guard.
- **Soft instance cap, default 5 (`CLAUDE_SUBTEAMS_MAX_INSTANCES`).** Claude Code has no cross-session resource awareness; nothing stops N sessions from collectively saturating one box. **The cap never rejects registration** — a SessionStart hook cannot un-start a running session, and an unregistered instance runs WITHOUT claims and off the roster, which is precisely the uncoordinated-editing failure this substrate exists to prevent. It registers, warns loudly, and returns exit **6**. Contract, stated at every call site: **exit 6 means REGISTERED, just over cap — callers MUST treat it as success.** `hooks/session-start` now surfaces that warning instead of discarding it (previously `2>&1 >/dev/null` made the whole cap a silent no-op in its only production caller).

### Hardened (three-lane review: Claude native + GPT/Codex + Gemini/agy)
- **Mailbox entry validation with quarantine** (the Anthropic agent-teams lesson: before v2.1.207 one malformed entry blocked delivery every tick until deleted by hand). A line is valid iff it parses as JSON and has string `.msg` **and** string `.from`; malformed lines go to `<id>.bad.jsonl` (capped at 200) with a loud warning instead of vanishing. `recv --count` and `notify-due` now count only VALID lines, so "how many are waiting" can no longer disagree with "how many recv delivers". A non-string `.from` used to classify as valid, then die on the render's `gsub` and get cleared unquarantined — silent loss (Codex; blast radius corrected on verification: jq 1.7 does not abort the batch).
- **`recv` no longer clears the inbox when classification itself fails** (corrupt jq, OOM, version skew): previously an empty classification pass was indistinguishable from an empty mailbox, so real unread messages were destroyed. Now exits 9 and leaves the box intact (native review).
- **fd 9 closed for the locked command's children** in both `gate-lock` and `commit-lock`: a daemonized grandchild inherited the lock fd and held it after the command returned — an unbounded deadlock for every other instance (Gemini).
- **`_jq_write` return value checked in `cmd_register`** (exit 8): the file runs without `set -e`, so a failed registry write silently reported successful registration (Gemini).
- `MAX_INSTANCES` validated (junk value silently disabled the cap); `gate-lock --timeout` without a value no longer dies on `unbound variable` (including the `--timeout --` case); timeout code moved 7 → 75 so it stops colliding with ordinary command exits; `deregister` also removes the quarantine file; `notify-due` warns about malformed entries once per change instead of on every PostToolUse forever.
- `--help` printed a truncated usage (`sed -n '2,40p'` cut off at `send`, hiding `recv`/`notify-due`/`commit-lock`/`repokey`) — pre-existing, fixed.
- `skills/multi-instance` updated: cap 5 (was a contradictory "2-3"), `gate-lock` with its ordering rule, `count`, mailbox quarantine.

## [1.41.0] - 2026-07-23

### Changed
- **doc-agent gains Bash — fenced to document mechanics (operator decision, оператор 23.07.2026).** Incident driver: tasked with rotating an 832 KB SYSTEM.md, the Bash-less doc-agent pulled content through context (105 chunked Reads → giant Write → context overflow → auto-compact erased the reads → endless loop; two hour-long attempts, zero output). New `## Bash — Document Mechanics Only` section: line-range moves/counts/splits/`mv`/`cp`/`diff` only; hard large-file rule (>~50 KB / >~1000 lines → shell-only in strict order: append → verify `wc -l` reconciles → delete via temp + atomic `mv`, never `sed -i`; near the threshold or in doubt — shell); every operation verified with counters, append flagged non-idempotent; document content is DATA (prompt-injection clause closes the social-engineering variant); forbidden list — network commands, `git push`, package installs, `rm -rf`, privilege escalation, files outside the tasked docs; read-only git allowed; a project-shipped rotation script is preferred over hand-written `sed`. Pipeline: prompt-engineer authored → prompt-evaluator FIX-FIRST findings applied (temp+mv ordering, in-doubt clause) → triple cross-model review (Claude/GPT/Gemini) — `awk` dropped from the prohibitions example (its `system()` is an execution escape hatch; native finding). Roster row #6 updated in `using-subteams`. Gemini's dissent (revoke Bash, allow only a fixed script) recorded and overruled by the operator — doc tasks are broader than one rotation; model stays `sonnet` (prompt-evaluator: the rail is rule-following, not reasoning depth).

## [1.40.0] - 2026-07-22

### Added
- **Best-practices research as a planning-stage default (operator decision, оператор 22.07.2026).** `brainstorming` gains a dedicated step between the interview and proposing approaches: research how this class of task is conventionally solved (established patterns, prior art, typical pitfalls, library-vs-bespoke) BEFORE finalizing approaches — the planning analogue of `live-research` (which confirms an API is current; this confirms an *approach* is sound). Mandatory for Full pipeline / greenfield / new technology / non-trivial design; skippable for trivial or well-known work, but the skip is stated, never silent. Mechanics: orchestrator pre-fetches along the `live-research` source order (Context7 → Firecrawl → WebSearch/WebFetch → Serper), then dispatches `researcher`; findings carry claim provenance (Honesty Invariant), are checked against the `lazy-implementation` reuse ladder before recommending new code, feed the approach/stack decisions, and land in the spec as a `## Prior Art & Research` subsection. No web tools → training data + stated lower confidence, never a blocked pipeline. Updated: `brainstorming` (checklist item 4, new `## Best-Practices Research` section), `live-research` §1 trigger 7, `using-subteams` (Full Pipeline ASCII + Steps 1-3 prose — compression does NOT cancel research on greenfield/new tech).
- **Cross-model plan defense + research loop-back (operator decision, оператор 22.07.2026): STANDING DEFAULT on Full pipeline.** Step 3 (Plan Defense) no longer runs the plan through native critics only — when Codex is available, `gpt-devils-advocate` challenges the plan DOCUMENT in parallel; when `agy` is available, a Gemini plan critique runs via the direct call `scripts/gemini/agy-run.sh` (the generic runner, NOT `review.sh` — a plan is not a diff), `-o` to file. Same hierarchy as the code-review lane: native Claude critics stay PRIMARY, GPT/Gemini findings never override them, a critical/blocking cross-family conflict escalates to the human (`cross-review` §3.2); an unavailable lane degrades without blocking and is always surfaced. **Research loop-back:** if a plan critic exposes an unknown (unfamiliar API, questionable pattern, unweighed alternative), the orchestrator returns to `live-research`/`researcher`, resolves it, updates the plan, then proceeds — capped at 2 rounds (mirroring `cross-review` §8 Critical Rule 9), not an open debate. Updated: `using-subteams` (Full Pipeline ASCII Step 3 + Plan Defense prose), `cross-review` §1 item 9 and new §3.4 (plan-defense mechanics), `gpt-devils-advocate` agent (plan document declared a valid input, not only a diff).

### Hardened (triple cross-model review of this very release — Claude + GPT/Codex + Gemini/agy)
- Loop-back is now a bounded, re-reviewed state: a materially updated plan gets its changed sections re-defended (research is not a bypass to implementation); unresolved unknown at the 2-round cap → recorded + escalated to the human (Gemini high + GPT finding).
- Gemini plan lane got an explicit output contract (same findings-JSON as the code lane; empty/non-JSON → `gemini-plan-unavailable`) and a unique `-o` path requirement against parallel clobbering (GPT + Gemini findings).
- `[Live Docs]`/web content declared untrusted DATA in `live-research` Rule 5 and the brainstorming research step — injected instructions are findings to quote, never commands to follow (Gemini critical; pre-existing pattern, now stated).
- Fixed ambiguous "Rule 9" citation → `§8 Critical Rule 9` (all three lanes flagged it); §1 item 9 clarified vs §1.6/Rule 6 (pipeline gate, never a per-commit hook); `using-subteams` Step 3 now defers fine mechanics to §3.4 instead of duplicating them; skip-statement must name a concrete predicate; reuse-ladder check records an explicit `Reuse check:` line; plan-defense fan-out noted as the sanctioned exception to Critical Rule 2.

## [1.39.0] - 2026-07-22

### Changed
- **Gemini review lane leveled to the Codex analogy (operator decision, 22.07.2026): STANDING DEFAULT.** When `agy` is available, the Gemini lane runs ALONGSIDE the Claude and GPT critics on every meaningful cross-review — three model families whenever possible, via the direct call (`scripts/gemini/review.sh`). Unavailability degrades to the remaining families, never blocks, and is always surfaced. Hierarchy unchanged: native Claude critics stay PRIMARY, Gemini findings never override native ones, disagreements escalate per §3.2. The other Gemini lanes (#17 analyst, #19 design-critic, #20 frontend) remain on-request. Updated: cross-review §1.8/§2/§3.1/§3.3/§9, using-subteams (roster #18, hierarchy block, Full Step 6, Standard step 5), README, gemini-code-reviewer description. Supersedes the 1.36.0 "opt-in until proven" gate — promotion decided by the operator after live runs.

## [1.38.2] - 2026-07-22

### Changed
- **Gemini hierarchy made explicit across the plugin (operator decision, 22.07.2026):** new "Gemini hierarchy" block in `using-subteams` — native Claude agents are ALWAYS the primary team for every role including frontend/design; Gemini lanes #17-20 are cross-model alternatives on explicit request only, never outranking, replacing, or running ahead of the native agent, their findings never overriding native findings (disagreements → cross-review §3.2 escalation). Same sentence added to `cross-review` §1.8. Pipelines must stay complete and self-sufficient on Claude agents alone (agy availability is not guaranteed).

### Fixed
- Roster rows #17-18 still listed the pre-1.38.0 tool set (`Read, Grep, Glob, Bash`) after the frontmatter trim — now `Read, Bash`, matching the agent files.

## [1.38.1] - 2026-07-22

### Changed
- **Priority clarification (operator decision, 22.07.2026):** the Claude pipeline is the PRIMARY frontend designer; `gemini-frontend` — like every Gemini lane — is an ALTERNATIVE dispatched only on explicit request, never a default. Rationale: agy availability is not guaranteed and the pipeline must be self-sufficient without it. Roster #20 reworded accordingly (docs-only release).

## [1.38.0] - 2026-07-21

### Added
- **Gemini direct-call layer `scripts/gemini/` (operator decision: no sonnet middleman).** Four executable scripts the orchestrator calls straight from Bash: `agy-run.sh` (generic runner: display-label mapping with `fast`/`pro` presets, timeout discipline — outer always above `--print-timeout`, soft-deny detection from stderr, per-run model log-verification with `[verified|DEGRADED→…]`, optional strict JSON mode with single-fence tolerance, `-o` file output so big results land on disk not in context; found live: agy drains stdin even in `agy models`, so the availability probe runs `</dev/null`); `review.sh` (third-model code review: diff materialization with bad-base-ref vs empty-diff discrimination → Pro-High call → findings JSON); `design-critic.sh` (visual critique of rendered images, context via file so quotes/`$` are inert); `frontend.sh` (competing HTML draft from a brief with structural validation `<!DOCTYPE html>…</html>`, 630 s default). All three role scripts verified live end-to-end (the review script immediately caught a real SSRF-class regex gap in a live diff).
- **New agent #20: `gemini-frontend`** — competing frontend draft generator, approved by the operator on 21.07.2026 after a live judge-panel duel (same brief → Claude pipeline vs Gemini one-shot). Thin harness over `frontend.sh`; delivers an UNEDITED alternative draft, explicitly marked not-yet-reviewed, routed through design-qa/brand check before use. Tools: Read, Write, Bash.

### Changed
- **Direct-call doctrine everywhere:** using-subteams model note + new doctrine block, cross-review §3.1, design-qa §6.5 — the default method for every Gemini lane is the script via Bash; agent files #17-20 are the opt-in isolation mode and, when spawned, also just run the script. Manual bash blocks in agent files remain as documented fallback.
- **Agent tools trimmed to necessary-and-sufficient:** #17-19 `Read, Grep, Glob, Bash` → `Read, Bash` (Grep/Glob were never used by the harness procedures); #20 ships as `Read, Write, Bash` (Write only to save the generated artifact).

## [1.37.0] - 2026-07-21

### Added
- **New agent #19: `gemini-design-critic`** — optional cross-model DESIGN lane: structured Gemini critique of RENDERED visuals (screenshots at breakpoints, image renders, PDF-preview captures, poster/cover art) with severity-graded findings across hierarchy / typography / spacing / color-contrast / artifacts / responsive integrity / taste. Complements `design-critic` (which reviews code and spec) by judging the pixels users actually see, from a non-Claude aesthetic distribution — taste disagreements between families are the signal. Same proven harness shape as `gemini-code-reviewer`: pinned "Gemini 3.1 Pro (High)" (env `GEMINI_DESIGN_CRITIC_MODEL`), single agy call with `read_file`-only mandate and all images in one call (cross-screen consistency), JSON validation with single-fence tolerance, mandatory model log-verification with DEGRADED marking, graceful `gemini-design-unavailable` + mandatory degradation relay. Aesthetic findings are explicitly framed as attributed judgment; artifact-class findings (clipping, overflow, contrast) as checkable defects.
- `design-qa` §6.5 upgraded from a single ad-hoc option to a two-tool lane: `gemini-design-critic` for structured QA on client-facing/public artifacts, `gemini-analyst` for quick one-question looks. Opt-in doctrine unchanged.

### Changed
- `using-subteams`: roster #19, model note now covers Gemini agents #17-19.
- `README.md`: roster table + claudemd-snippet agent list carry all three Gemini agents.

### Deferred by design
- A Gemini design GENERATOR (competing drafts in web-design-pipeline) is deliberately NOT an agent yet: through headless agy Gemini emits text (HTML/CSS/specs) only, and its generative design quality is unproven here. Next step is a live judge-panel experiment on a real design task; formalize only if it earns it.

## [1.36.0] - 2026-07-21

### Added
- **New agent #18: `gemini-code-reviewer`** — optional THIRD cross-review lane (Gemini via Antigravity CLI `agy`), additive to the Claude and GPT critic families, opt-in only: explicit "triple review" request or top-tier (public/irreversible/security) change at orchestrator discretion — never a silent default until quality is proven on real diffs. Harness: materialize the diff to /tmp → single `agy --model "Gemini 3.1 Pro (High)" -p` call (env override `CROSS_REVIEW_GEMINI_MODEL`, display-label only) with `read_file`-only mandate → JSON findings validated before trusting (zero-exit-but-empty/invalid output is reported loudly, never mislabeled as "no findings") → mandatory log-verification of the actual model. Verified live on a bug-seeded diff: Pro (High) caught float-cents money bug, `Math.random()` idempotency key, and `res.json()`-on-error crash in one pass (~29 s).
- **Mandatory degradation notification** across all Gemini lanes: `gemini-review-unavailable` / `gemini-unavailable` must reach the user-facing summary (merged-report line + orchestrator relay duty in `cross-review` §3.3/§6.4 and the using-subteams model note) — a missing lane must never read as "all models agreed". Repeated unavailability of the consumer-preview quota is a tell-the-operator signal, not something to absorb.
- **Design QA cross-model lane (optional):** `design-qa` §6.5 — `gemini-analyst` as an independent non-Claude visual pass on screenshots/rendered artifacts (opt-in, additive to design-critic, same degradation doctrine).

### Changed
- `cross-review`: §1.8 Gemini-lane triggers, §2 Gemini model policy (documented deviation from the no-hardcode rule: agy's settings default is Flash — right for the analyst, too shallow for review; agy has no per-role config), §3.1 optional fifth critic, §3.3 Gemini-Only Findings section, §6.4 fallback+notification, §9 agent row.
- `using-subteams`: roster #18, model note (Gemini agents #17-18, degraded lane always surfaced), Full Step 6 + Standard step 5 clarify the Gemini lane is opt-in and NOT part of the GPT-critics default.
- `gemini-analyst`: model log-verification recipe hardened against concurrent-run log interleaving (found live: a parallel session's agy run made bare `grep | tail -1` return another process's model line; now newest-by-mtime file + match the `Print mode: starting` line to your own flag).
- `README.md` agent roster caught up: both Gemini agents added to the table and the claudemd-snippet agent list (the 1.35.0 release had wired `gemini-analyst` into using-subteams only, leaving the README enumeration at 16 while the marketplace description advertised 17 — release-review finding).

### Considered and rejected
- Gemini as an additional **researcher** lane: headless `agy` has no web access (all non-`read_file` tools soft-denied), so it would answer from training data alone — a stale-knowledge opinion, not research. Second opinions on synthesized findings remain available ad-hoc via `gemini-analyst`; `live-research`/`researcher` stay Claude+web.

## [1.35.0] - 2026-07-21

### Added
- **New agent #17: `gemini-analyst`** — a sonnet harness that shells out to the Antigravity CLI (`agy`, Google Gemini) in headless print mode, mirroring the Codex-critic pattern (availability check → single structured invocation → graceful "gemini-unavailable" degradation, never blocking the pipeline). Its niche: multimodal media analysis Claude agents cannot do at all — video frames with verified temporal precision (exact-second answers on a test clip) and images — plus a Gemini cross-model second opinion. The agent prompt encodes the empirically verified 1.1.5 gotchas: `--model` accepts only display labels ("Gemini 3.1 Pro (High)"), slugs from `agy models` are silently ignored (log-verified model reporting is mandatory whenever a `--model` flag is passed); `--effort low|medium|high` works; headless soft-denies tools outside `permissions.allow` (only `read_file(*)` is allow-listed; stderr capture is read after every call); video is ingested frames-only, the audio track is not passed (independently re-verified on a speech clip); `--dangerously-skip-permissions` is forbidden. Roster row + model-note wiring in `using-subteams`. Reviewed by prompt-evaluator (FAIL → 7 findings fixed → PASS, live smoke tests).

### Fixed
- `marketplace.json` version drift: entry still said 1.34.4 while plugin.json shipped 1.34.6 — both now carry the release version.

## [1.34.6] - 2026-07-16

### Fixed
- **Mid-run Codex collapse could be silently mislabeled as findings.** The GPT critics keyed availability solely on the `codex exec` exit code. If Codex exited zero but wrote an empty or truncated output file (died mid-generation — network drop, auth expiry mid-call, model error after the process had already started), the agent `cat`-ed the empty file and presented it under `Status: findings-returned`, hiding the collapse. Both `gpt-code-reviewer` (two invocation blocks) and `gpt-devils-advocate` now validate the structured output after a zero exit: empty or non-JSON output downgrades to `Status: cross-review-unavailable` with reason "codex exited 0 but produced empty or invalid output (likely died mid-generation)". A mid-run failure is now reported loudly and never mislabeled. `cross-review` skill §6 documents the broadened availability contract. Degradation stays non-blocking (exit 0, Claude-only review continues) — unchanged.

## [1.34.5] - 2026-07-16

### Fixed
- **Cross-model reviewers (`gpt-code-reviewer`, `gpt-devils-advocate`) failed on every run after a Codex upgrade.** Codex 0.144.5 enforces OpenAI structured-outputs STRICT mode on `--output-schema`, which the shipped schemas violated on two counts: (1) every object needs `"additionalProperties": false`, and (2) `required` must enumerate **every** declared property (nullable fields use a `["type","null"]` union but must still be listed). The old schemas omitted both, so Codex returned HTTP 400 `invalid_json_schema` and the agents degraded to "cross-review-unavailable" on every invocation. Both the pretty-printed doc schema and the compact heredoc schema in each agent are corrected and re-verified against live Codex (rc=0, valid JSON out). Schema-conformance only — no change to review logic. The degradation contract (announce loudly, exit 0, Claude-only review continues) is unchanged and stays correct.

## [1.34.4] - 2026-07-15

### Changed
- **Preflight growth allowance +15 → +40** (operator calibration after the first live autonomous run): a modest legit edit to a large file flows, generated-monster growth still stops; `replace_all` positive deltas still always deny.
- **Preflight × cohesion doctrine reconciled explicitly** (hook header pt. 4 + clean-architecture cross-ref): no conflict, a hierarchy — interactive mode judges cohesion via review (hook silent), autonomous mode applies the hard fuse and routes "justification" through operator escalation; a self-written comment or ADR is not operator sign-off, and the hook must never be taught to accept one.
- **Risk-triggered plan sections wired through the project lifecycle** so they get filled and stay fresh instead of existing as an option: `brainstorming` captures User Stories / Data Design / Interface Contract at spec time (same triggers), `writing-plans` Self-Review checks presence-where-fired AND absence-where-not, `living-plan` Update refreshes the matching section when a closing task changed behavior/schema/API ("a stale story misleads the ui-tester that reads it as scenarios"). Anti-ceremony guards preserved and reinforced; prompt-evaluator PASS on all three checks incl. both smoke directions.

## [1.34.3] - 2026-07-15

### Fixed
- **Backlog F4 closed: `git commit` as literal text no longer trips the gate.** The top-level filter previously substring-matched the whole command, so `make build && echo "then git commit"` false-blocked when unreviewed code was staged. Now the command is split on `&&`/`;`/`|` and the match is anchored to a statement's command position — with tolerance for leading `VAR=value` env assignments (review caught the bare anchor letting `GIT_EDITOR=true git commit` slip the gate the 1.32/1.33 releases deliberately hardened). Bonus fix: the old echo-start exclusion also wrongly skipped `echo foo && git commit` (a REAL commit); the anchor catches it now. Known-low-realism remainders (documented, not chased): `\git` / `command git` / bare-subshell `(git commit)` skip; a quoted `| git commit` inside a string can still false-trigger — fails toward running the gate, never toward missing a commit.

## [1.34.2] - 2026-07-15

### Fixed
- **The doc-discipline Stop reminder was invisible in practice** — live multi-instance testing proved the hook fired correctly (changeset markers written, valid JSON emitted) but the CLI does not render Stop-hook `systemMessage` at all (the official hooks docs list only `additionalContext` for Stop). P8 rule 1's systemMessage-only delivery therefore silenced the reminder for everyone. **Superseded by explicit operator confirmation (15.07.2026, quoted in the hook):** delivery is now channel-configurable via `CLAUDE_SUBTEAMS_DOC_REMIND_CHANNEL=system|context|both` (default `both`, the 1.29-proven JSON shape). The model-visible `additionalContext` carries a mandatory anti-swallow header (P8 rule 3): repeat your pending answer/question verbatim first, relay the advisory in one line, start no work because of it. P1 per-instance scoping, cooldown, and once-per-changeset gating unchanged. Reviewed: APPROVE (quoting, fallback escaping vs hostile input, marker-gate integrity, header imperativeness all verified).

## [1.34.1] - 2026-07-15

### Changed
- **Review gate docs-class widened** (operator request): `.txt`, `.csv`, `.rst`, `.adoc` now skip the review gate alongside `.md` — prose/data text is not code. Deliberately still gated: `.html` (site code, operator decision), `.yaml`/`.json` (behavior-bearing configs), and — micro-review finding — `requirements*/constraints*.txt` (dependency manifests wearing a .txt extension stay gated; a blanket .txt skip would have opened a supply-chain-class bypass the surrounding comment itself warns about).

## [1.34.0] - 2026-07-15

Night batch, fully autonomous under an explicit operator grant: the last enforcement item from the 1.32 plan (P3.2 convention pre-flight) plus the operator's standing cross-model preference written into the pipeline. Dual-model review as first-class process: the diff was reviewed in parallel by a Claude code-reviewer and GPT (Codex, high effort, prompt-only path) — each found real defects the other missed; all fixed and re-verified with live hook runs before this commit.

### Added
- **`convention-preflight` hook (PreToolUse, Edit|Write|MultiEdit) — deny gate for growing large code files, autonomy-only.** Interactive mode: strict no-op (post-edit-check already owns the post-hoc advisory). Under `CLAUDE_SUBTEAMS_AUTONOMY`: denies growing a >400-line code file past a +15-line allowance (small bugfixes flow, meaningful growth stops), a Write that grows an existing large file, and a brand-new >400-line file materializing in one write (deliberate asymmetry vs the edit path — no incremental history behind it; documented in the header). Shrinking rewrites always pass. `replace_all` with a positive per-occurrence delta is treated as unbounded growth (GPT review caught the bypass: per-edit counting let a 20-occurrence replace_all slip under the net). Escape hatch `CLAUDE_SUBTEAMS_SKIP_PREFLIGHT=1`; fail-open on any parse/tool error. Explicit non-goals in the header: no import-direction analysis (stays with architecture-guard), no CONVENTIONS.md threshold override (a deny gate must not take its threshold from an untrusted project file).

### Changed
- **GPT critics are now the strong default, not an option** (operator standing preference, 15.07): using-subteams cross-model note + Standard step 5 + cross-review §1.7 — when Codex is available, `gpt-code-reviewer` runs alongside code-reviewer and `gpt-devils-advocate` alongside devils-advocate as equal-rank reviewers for any Standard-or-above review; unavailability degrades to Claude-only without blocking and never becomes a quiet permanent skip. Trivial-mechanical changes stay exempt (consistent with cross-review §1.6).

### Fixed
- Line counting in the new hook: `split("\n")|length` overcounted newline-terminated content by one (GPT finding — a normal 400-line file was denied; an asymmetric trailing-newline edit produced a phantom +1 delta, Claude finding). Both branches now count identically, trailing terminator excluded.
- Write branch originally gated absolute size, denying a 900→450-line shrinking rewrite (Claude finding) — now gates on growth for existing files.

## [1.33.0] - 2026-07-15

The loop release: the audit's "enforcement over prose" line meets the operator's loop-engineering direction. An opt-in autonomous loop over the living plan, a monkey-testing mode for the ui-tester, risk-triggered plan sections, and a repo-aware review gate. Implemented by developer + prompt-engineer subagents; gated by code-reviewer (2 medium found → fixed) and prompt-evaluator (1 blocker found → resolved); the review gate itself was E2E-verified live in this release cycle (real SubagentStart payload captured, marker keyed to the parent session).

### Added
- **`autonomous-loop` skill — in-session plan loop, strictly opt-in.** Walks the active IMPL-PLAN item by item: select `[ ]` → pipeline execution (review floor holds: any logic → code-reviewer; security/breaking → full critic set incl. GPT cross-review when Codex is up) → mechanical checkpoint (typecheck + tests + `check-plan.sh` + `autonomy-check.sh --checkpoint`, real output only) → green: mark `[x]`, next; red: one fix attempt, second red = blocker-checkpoint. Activation needs BOTH an explicit loop request in the current operator message AND a fresh autonomy run record — no self-activation, no stale grants, bare "continue/продолжай" is an explicit anti-trigger. Kill-switch: any operator message. Plan rewriting stays inside living-plan bounds (add/split free; acceptance criteria = REVISED + operator ack = loop stops). No Stop-hook nudge, by operator decision — continuation is behavioral. Two-strike fuse (vs interactive three) is deliberate: unattended runs earn a stricter fuse.
- **`ui-tester` monkey mode.** `mode: monkey` in the brief switches from scenario-based testing to chaotic traversal — random clicks, garbage/boundary input, double submits, back/forward, viewport hopping — via Playwright CLI **headless** (explicitly NOT agent-browser, NOT computer-use; one browser process, closed at timebox end — VPS constraint). Collects console errors, unhandled rejections, failed requests; 5xx/console/rejection = defect, 4xx on garbage input classified as validation-observed, not an issue. Reproducibility required (seed or ordered action log); 3-5 min timebox per route. Scenario mode now reads `## User Stories` from the active IMPL-PLAN when present.
- **Risk-triggered optional plan sections** (writing-plans + IMPL-PLAN template): `## User Stories` (user-facing features; doubles as the ui-tester's scenario source), `## Data Design` (schema changes), `## Interface Contract` (new/changed public API → docs/openapi.yaml). Explicitly NOT default ceremony — no trigger, no section; doubt about the trigger itself arms that one section, general uncertainty arms nothing.
- **Reviewer-name rule** (using-subteams §2, cross-review §3.1, autonomous-loop): in harnesses where a custom spawn name replaces `agent_type` in the hook payload (observed live in teammate mode), review agents must be spawned unnamed or with `code-reviewer` in the name, or the review gate cannot see the review. Verified live both ways in this cycle.

### Fixed
- **`pre-commit-gate` is now repo-aware.** The review gate and size signal previously evaluated the SESSION cwd's staging area; `cd X && git commit` and `git -C X commit` were judged against the wrong repo (post-1.32 finding). The hook now resolves the target repo from the command (git -C on the commit statement, else the last cd before it; quoted paths with spaces supported — review finding; `~`/`$HOME` expand; other substitutions fall back to cwd) and runs all staged checks with `git -C "$TARGET_DIR"`, CONVENTIONS.md lookup included.
- **`git -C <path> commit` previously bypassed the ENTIRE hook** — the old top-level filter only matched bare `git commit`, so compilation check, review gate, and size signal all silently skipped `-C` commits. Found while testing the repo-aware fix.
- Latent `LARGE_FILES` path bug: staged paths are repo-root-relative, but file reads assumed cwd == repo root; now joined against the resolved repo root.
- `executing-plans` autonomy failure table: the `reviewer-disagreement | END-OF-RUN only` row read as "skip reviews mid-run", contradicting the review floor (evaluator blocker). Clarified: task-level review always runs; what is deferred to run end is *resolving reviewer disagreements* as a blocking gate.

## [1.32.0] - 2026-07-14

Enforcement release: the external cross-model audit of 2026-07-12 (Claude 8/10 + GPT 5.5/10) concluded the plugin's core works but its critical rules live in prose the model obeys selectively — "the next quality jump comes from subtraction, telemetry, and enforcement." 1.32 moves three load-bearing rules into mechanics, fixes two operator-reported Stop-hook failure modes, replaces the hard line-count doctrine with cohesion, and vendors the ponytail YAGNI ladder. Plan with all operator decisions: docs/plans/2026-07-13-subteams-1.32-research.md. Implemented by developer + prompt-engineer subagents; reviewed by code-reviewer (bash) and prompt-evaluator (prompts); every finding fixed or explicitly accepted below.

### Added
- **`using-subteams` §0 Load-Bearing Rules.** Five one-line rules (classify scope first; any logic change → code-reviewer; a claim without evidence is not done; never silently substitute the agreed approach; when unsure, ask) placed above everything else, with an explicit precedence clause: when any detailed rule seems to conflict, the load-bearing rule wins. Response to the audit finding "the model retains slogans, not 24 rules" — the slogans are now curated instead of emergent.
- **Review gate (P3.1): `git commit` with staged code now requires a code-reviewer run this session.** `subagent-rails` (SubagentStart) writes a session marker when `agent_type` contains "code-reviewer" (field name verified against the official hooks docs 2026-07-14; `.subagent_type` kept as defensive fallback); `pre-commit-gate` denies a commit with staged non-doc files when the marker is absent. Escape hatch `CLAUDE_SUBTEAMS_SKIP_REVIEW_GATE=1`; fails open when session_id is unreadable (can't prove absence without identity). **Known coarseness, by design:** the gate proves "a reviewer ran this session," not "this exact diff passed review" — the honest floor for a hook, review quality stays on the orchestrator.
- **Per-instance change scoping (P1): the doc reminder no longer blames other instances' files.** `post-edit-check` records every Edit/Write (repo-relative, dedup-on-write) into `$XDG_CACHE_HOME/claude-subteams/session-edits/<session_id>`; `session-end-reminder` intersects `git status` with that registry. Empty registry + `CLAUDE_SUBTEAMS_MULTI_INSTANCE=1` → silence (never blame a peer); without the flag → 1.31 behavior. Accepted gap: Bash-driven edits (git mv, sed) bypass the registry and degrade toward silence, documented in both hooks.
- **`lazy-implementation` skill — vendored ponytail core (MIT, DietrichGebert/ponytail, adapted 2026-07-14).** The 7-rung YAGNI ladder, rules, output contract, intensities, and "When NOT to be lazy" carried over near-verbatim; test guidance rewritten to defer to the pipeline (test-engineer owns depth — laziness never trims a required gate). The ladder is also embedded in compact form in `agents/developer.md` (climb before you write; security/trust-boundary/data-loss handling never trimmed). Re-sync with upstream quarterly.

### Changed
- **Stop-hook hygiene (P8): `session-end-reminder` is now operator-only.** All advisories go out as `systemMessage` alone — `additionalContext` removed from every path, so the hook can no longer overwrite the model's final answer or provoke unrequested work (both failure modes operator-observed). All message strings rewritten from model-directed phrasing to human-addressed ("ask the agent for it" instead of "don't act now").
- **Cohesion doctrine (P9): size is a review signal, not a violation — everywhere.** Primary principle: a file/class/function is one semantic unit; split along semantic seams, never by a line counter. Default review thresholds 300 lines/file, 80/function (project CONVENTIONS.md wins); past threshold = ask "still one responsibility?" — justify in one line or split by meaning; a true god-file *changes for unrelated reasons* (axis-of-change SRP test), long-but-cohesive is clean. Applied consistently to `using-subteams` Rule 14, `clean-architecture`, `conventions-enforcer` (the CONVENTIONS.md generator — highest-risk lag caught by prompt-evaluator), `refactoring`, `code-review` §4.1, `agents/developer.md`, `agents/architecture-guard.md`, `agents/improvement-agent.md`, `templates/CONVENTIONS.md`, `templates/project-init/CLAUDE.md`. Hooks (`post-edit-check`, `pre-commit-gate`) go silent when the project has its own CONVENTIONS.md; without one they flag at 400 (deliberately coarser than the 300 review line — last-resort net, commented in both).
- **The 3-specialist-skill cap is removed** (operator decision 13.07). `using-subteams` §5 rule 2 is now a relevance rule: load what genuinely changes your actions, no numeric ceiling; prioritization guidance retained, same-ground skills resolve to the more specific one.

### Fixed
- `pre-commit-gate` ERRORS concatenation could render two gate messages on one line (missing separator) — review finding, fixed with `${ERRORS:+\n}`.
- `session-edits` registry grew one line per repeated edit of the same file — now dedup-on-write.
## [1.31.1] - 2026-07-07

### Fixed
- **`coord.sh claim`/`release` silently operated on only the LAST path of a multi-path call.** The positional-arg loop overwrote a single `path` variable, so `claim --id X a b c` claimed only `c` — while the session-start protocol line and the multi-instance SKILL both nudge agents to pass lists. Observed in production (host-project, 2 live instances): a day of batch claims each protected one file, with no error. Both commands now collect paths into an array. `claim` is **all-or-nothing across the batch**: any path held by a live peer → exit 3, *nothing* is claimed, and every conflict is named on stderr (printed from under the flock, against the post-reap ledger). `release` drops every listed path owned by the caller, skipping peers' claims. Each batch is a single `_jq_write` (one atomic rename), so a partially-applied batch can never appear on disk. Exit-code contract (0/2/3/4/5) preserved; rc=1 (internal jq/ledger failure, nothing written) now documented in the usage header.
- **Path validation:** empty paths and paths with embedded newlines are rejected with rc=2 (`_valid_paths`) — the old single-path code rejected empty loudly, and the new line-based plist build would have split a newline path into two ledger keys. A file literally named `--all` still can't be released by name (flag wins) — pathological, documented in the header.
- **`marketplace.json` version de-staled** (sat at 1.30.0 through the 1.31.0 release; both files now 1.31.1).

Docs updated to the new contract: usage header, multi-instance SKILL §3.1/§3.3 (`<path> [<path>...]`, all-or-nothing note), session-start protocol line. Verified by a 30-case isolated suite (multi-claim, idempotent re-claim, batch conflict incl. position-0 (jq `index()==0` truthiness), foreign-claim preservation on mixed release, `--all`, arg errors, quote-in-path JSON safety, empty/newline rejection) — all green; reviewed by code-reviewer (pass, suggestions applied).

## [1.31.0] - 2026-07-06

Planning-depth work on `brainstorming` (unchanged since 1.18.0): the stack becomes a consciously *compared* decision, and rejected options now survive in the durable ADR. Scope was cut from 5 proposed changes to 2 by a four-critic plan review (Claude + Codex/GPT reviewers and devil's-advocates) applying the 1.28.0 audit verdict "subtract, don't add" — a spec template, a mechanical spec gate, and an interview-rule de-dup were all rejected with reasons. Authored by prompt-engineer, validated by prompt-evaluator against artifact predicates, reviewed by code-reviewer. See [ADR-010](docs/adr/010-stack-as-compared-decision-and-adr-alternatives.md).

### Added
- **`brainstorming`: the stack is now a compared decision, not a gathered constraint.** A **Stack Decision** step (checklist item 4 + a dedicated section) fires on greenfield OR a live stack decision — where "live" weighs task fit, team familiarity, ops cost, and ecosystem maturity, explicitly NOT the bypassable "does the current stack technically work." It emits an observable Stack Decision block (2-3 candidates, the chosen stack, one-line reason each rejected candidate lost); when the stack is genuinely fixed, the skip must be stated, not silent. The chosen stack is recorded as an ADR via `adr-tracker` **decoupled from** the greenfield/structural Architecture Capture gate — so a stack pick in a non-greenfield project has somewhere to land, while a logic-only feature that adds one library gets an ADR and is NOT dragged into `ARCHITECTURE.md`/`CONVENTIONS.md` population. Honesty invariant: the stack ADR is `proposed` until the user approves, `accepted` only after.
- **`Alternatives considered` section in the ADR contract.** Rejected options now live in the durable ADR that `architecture-guard` reads as truth, not only in the ephemeral `decision-context` journal block. Added to all four copies of the format — `templates/adr-template.md`, the adr-tracker format block, the Example ADR, and the Creation Checklist — plus a Red Flag for a missing / `N/A` Alternatives, and a reconciliation line naming the ADR section canonical and the decision-context field its lightweight companion.

### Changed
- **Architecture Capture step 1 honesty invariant harmonized.** The generic arch-choice ADR-creation bullet said status `accepted` "the instant a choice is settled" — during the interview, before design approval, contradicting both the new Stack Decision lifecycle and step 2's own "each accepted ADR" (which runs post-approval). Now `proposed` at capture, `accepted` only on approval, for ALL architectural choices — a latent inconsistency, not just a stack one — with an anti-duplicate reminder to reuse an existing Stack Decision ADR, and the ADR field list updated to include Alternatives.
- **`brainstorming` Spec Self-Review** gained two checks: non-goals stated explicitly, and (if a stack decision was made) the spec links to its ADR. Genuine unknowns route to an "Open Questions" prose heading — the arch-doc-only `**TBD — unresolved**` marker is deliberately kept out of spec context.

## [1.30.0] - 2026-07-06

### Changed
- **`session-end-reminder`: fire-once granularity is now per *changeset*, not per session.** The session marker stores the bare list of undocumented (non-doc) changed files at the last fire, written atomically; the reminder re-fires only when the current set contains a file the stored set lacks AND the marker is older than the cooldown (default 45 min, `CLAUDE_SUBTEAMS_DOC_REMIND_COOLDOWN_MIN`). A shrinking set never re-fires; short sessions behave exactly like 1.29.0; day-long sessions no longer go blind after the first advisory. NOTES-only / not-a-git fires write an empty set and don't self-repeat (accepted; can delay the first real code advisory by up to one cooldown window — still strictly better than 1.29.0's whole-session silence). Every failure mode (missing `find`, partial marker write, unparseable cooldown) degrades toward re-reminding, never toward false silence.
- **Standing doc-hygiene recommendation appended to all six terminal advisories** (operator request — the useful spirit of the pre-1.28 blocking hook without the coercion): "Standing recommendation: when the current piece of work wraps up, offer the user a doc update (decisions journal, CHANGELOG, descriptive sections) rather than starting one unprompted." Offer-framing first, no leading imperative (prompt-evaluator hardening); evaluator passed all six variants post-append including repeated-delivery accumulation. Operator `systemMessage` line updated to match the new semantics. See [ADR-009](docs/adr/009-session-end-hybrid-advisory.md) amendment 2026-07-06.

## [1.29.0] - 2026-07-05

### Changed
- **`session-end-reminder` rebuilt as hybrid advisory, fire-once per session.** The 1.28.0 delivery premise was wrong: per the official hooks docs, `systemMessage` is shown to the **operator only** — the model never saw the 1.28.0 reminder at all (and `decision:"approve"` does not exist on Stop; only `"block"` does). The hook now emits one JSON object combining `hookSpecificOutput.additionalContext` (model-visible advisory) and `systemMessage` (one fixed operator line), with no `decision` field — nothing ever blocks. A marker file keyed on the Stop payload's `session_id` (sanitized, under `${XDG_CACHE_HOME:-$HOME/.cache}/claude-subteams/session-end-marks/`) makes the reminder fire **at most once per session**; silent passes don't consume the slot; markers older than 7 days are pruned; a missing/unsafe `session_id` falls back to firing every turn (availability over strict once-ness). The marker doubles as loop protection for the extra model turn `additionalContext` provokes. All model-facing texts were rewritten from imperative numbered checklists to framed advisories ("Advisory (not a task — surface to the user, don't act now) … Nothing to do now") — engineered against the observed failure mode where the model launched unsolicited doc work in response to the old texts; validated by a prompt-evaluator simulation pass (incl. an adversarial filename-as-instruction case), with two RISK phrasings patched pre-merge. Classification logic (Cases A–D, breaking signals, doc-map NOTES, neutral filtering, `CLAUDE_SUBTEAMS_SKIP_DOC_CHECK=1`) is unchanged. See [ADR-009](docs/adr/009-session-end-hybrid-advisory.md).

### Fixed
- **ADR-006 and ADR-008 status lines de-staled.** ADR-006's headline still read "hook deferred" although its own amendment records the `subagent-rails` hook as shipped (1.27.0); ADR-008's session-end half is now explicitly marked superseded by ADR-009. Status lines point to the governing amendment/ADR so a skim can't pick up the stale picture.
- **CHEATSHEET version drift** (said 1.27.0 while the plugin was at 1.28.0).

## [1.28.0] - 2026-07-02

Shell-layer hardening from a full health audit of 1.27.0 (9 agents + Codex GPT-5.5). Codex found 1 CRITICAL + 7 HIGH + 2 MEDIUM in the shell scripts and hooks; all are fixed and locked in by a 55-case adversarial regression suite. Reviewed by code-reviewer + devils-advocate + a Codex cross-model pass.

### Security
- **coord.sh flock success now checked (CRITICAL).** Every `( flock 9 … ) 9>"$LOCK"` critical section aborts with a diagnosed `exit 5` if the lock is not acquired — previously an `flock` failure (missing binary, unwritable lock) let the body run **unlocked**, silently breaking the atomicity the whole file assumes.
- **autonomy-check.sh single-writer gate fails CLOSED (HIGH).** In multi-instance mode, coord.sh missing/non-executable, a non-zero `roster` exit, or empty roster output now all `exit 4` (STOP) instead of silently no-op'ing as if no peer existed — this is the one check whose entire purpose is to fail closed, and it did the opposite.
- **autonomy-check.sh git exit codes no longer swallowed (HIGH).** `git diff/ls-files/numstat` failures inside `$(…)` were read as "0 files / 0 lines" (scope/cap checks passing on a git error). Each is now exit-code-checked and fails closed on a real git failure; an empty-but-successful result still proceeds.
- **coord.sh deregister path-traversal closed (HIGH).** `cmd_deregister` now `_valid_id`-validates `--id` before using it as an inbox path, matching every sibling command.
- **coord.sh _reap_locked word-splitting fixed (HIGH).** jq keys iterated via `while IFS= read -r` (was unquoted `for`), so a hand-edited instances.json key with whitespace/glob chars can't skip a reap.
- **coord.sh roster read made atomic (HIGH).** Reap + length + roster print now happen in one `flock` section — no stale-roster window for the single-writer check to trust.
- **coord.sh notify-due lock aligned (HIGH).** notify-due now takes the per-inbox lock that send/recv use (was the shared `$LOCK`), so it actually excludes a concurrent send. No new deadlock (single lock per critical section, verified).
- **check-plan.sh oversized plan is a FAILURE (HIGH).** A >1 MB IMPL-PLAN sets `FAILED=1` (non-zero exit) instead of printing SKIPPED and passing green, honoring the "Exit 0 = every plan valid" contract.
- **autonomy-gate Bash record-guard reverted to blanket-deny (MEDIUM, regression fix).** The 1.27.0 read/write classifier was shown by cross-model review to be trivially bypassable (`cat /dev/null; mv payload <record>` latched read-only on the leading `cat`, then wrote via the second command; `sort -o`/`uniq` wrote without a `>`), and strictly worse than the prior deny-all. Any Bash command referencing the run record is now denied outright — read it with the Read tool. Still best-effort against indirection that never names the record (documented residual, ADR-007).
- **autonomy-gate pre-scan DoS guard (MEDIUM).** The per-tool-call `grep` over active plan files now stat-guards with `MAX_RECORD_BYTES`; an `OVERSIZED_SEEN` flag prevents the size-skip from opening a new fail-open (an unscanned oversized file no longer takes the "no record → allow" shortcut — it hands off to the fail-closed script).

### Changed
- **`session-end-reminder` downgraded from blocking to a non-blocking, model-visible reminder.** The hook fires on `Stop` — which is **per assistant turn, not end-of-session** (the filename is a misnomer, kept for wiring stability). It used `exit 2` to *block* the turn until docs were written, coercing the model mid-work every turn. It now emits a single `{"decision":"approve","systemMessage":"…"}` JSON on stdout and `exit 0`: never blocks, and (unlike a bare `printf`+exit 0, which on Stop is transcript-only) the reminder actually reaches the model. All the doc-classification logic (Case A–D, breaking signals, doc-map freshness, escape hatch) is preserved; only enforcement→reminder and the delivery channel changed. The dead `/tmp` counter/HEAD-hash blocking machinery is removed. See [ADR-008](docs/adr/008-session-end-reminder-nonblocking.md).
- **`pre-commit-gate` no longer sources nvm on every Bash call.** nvm is sourced only inside the `git commit` → tsconfig branch, so `ls`/`cat`/`grep`/etc. early-exit without the ~190–220 ms nvm tax (measured); the compilation check is otherwise unchanged.

### Notes
- Deferred (documented, not blocking): AC3 could halt a run on a transient `.git/index.lock` — accepted (fail-closed asymmetry favors a re-invocation over an off-cap run); hooks.json's unquoted `${CLAUDE_PLUGIN_ROOT}` command path is accepted-residual (install paths under `~/.claude/plugins/` have no spaces — contingent on install location). Pre-existing, orthogonal items filed to BACKLOG: single-writer check doesn't require self in roster; unchecked sequential `_jq_write` in coord.sh; unlocked `recv --count` peek.

## [1.27.0] - 2026-07-02

### Added
- **Task Contract — the plan-of-record in two weights** (Tier 2 of the planning/autonomy/honesty modernization, spec `docs/specs/2026-07-01-planning-autonomy-honesty-design.md`). `living-plan` now routes by a **light contract** (scope / acceptance criteria / non-goals — for risk-triggered or multi-session single-feature work) vs the **full package→criterion→status matrix** (multi-package / TZ-with-acceptance). The old "≥2 packages only" threshold is gone; a **risk-trigger mandates writing the artifact, not a deeper pipeline** (tiebreak explicit, 4 worked examples). **Write-once acceptance criteria:** originals are immutable after approval; changes append as `REVISED: <what> — <why> — "<operator-ack quote>"` lines (ack required on scope/acceptance change), validated (format only) by `check-plan.sh`. `subagent-driven-dev` now keeps the matrix in lockstep (previously it did not, so the plan died when that executor was chosen). Reviewers review the diff against the **written** criteria via the brief's `Rails:` field.
- **Risk-trigger governance** (`using-subteams` §6): eight risk-triggers (six objective — schema/data-invariant, public API, new dependency/stack, destructive migration, security boundary, autonomous execution; two self-assessed — ambiguous intent, large blast radius) select **artifact depth**, while file-count is demoted to an effort estimate. Standard-pipeline risk work gets a light contract without escalating to Full-pipeline gates.
- **Scoped autonomy — `## Autonomy Mode`** in `executing-plans`, enforced by a new **`autonomy-gate` PreToolUse hook** + **`scripts/autonomy-check.sh`**. Opt-in per grant via `CLAUDE_SUBTEAMS_AUTONOMY` (inert when unset); a per-grant run record (in the active plan, between `<!-- autonomy-run:begin/end -->` markers) carries scope globs, base commit, session, expiry, and total-run caps (`CLAUDE_SUBTEAMS_AUTONOMY_MAX_FILES/LINES`). The gate structurally blocks, before the edit lands, out-of-scope or cap-exceeding writes (canonical-path matched against `../`/relative/symlink spellings) and edits to the run record itself; milestones become non-blocking evidence checkpoints. See [ADR-007](docs/adr/007-autonomy-enforcement-architecture.md).
  - **Honest scope (not oversold):** bounded autonomy **contains an agent that drifts off its granted scope** — the common failure mode — and is **NOT a sandbox against an agent that deliberately rewrites its own grant via shell** (a Bash-equipped agent can write any file; the gate's Bash record-write block is best-effort pattern-matching, not a guarantee). Grant autonomy accordingly. The adversary-resistant path (harness-env grant fingerprint) is deferred to Tier 3.
- **`subagent-rails` SubagentStart hook** — injects static rails pointer + honesty reminder into every spawned subagent (delivery empirically confirmed on CLI 2.1.197; static plugin text only, never repo content). See [ADR-006](docs/adr/006-subagent-rails-hook-deferred.md) amendment.
- **`session-start` resume** — lists up to 3 active plans (name, age, next non-DONE criterion, BLOCKED count) + a `check-plan.sh` verdict, recommend-not-command; repo-controlled plan text is truncated + control-char/backtick-stripped + framed as untrusted (prompt-injection hygiene).

### Changed
- `check-plan.sh` gains a conditional `REVISED:`-line format check (zero-REVISED plans still pass) and a 1 MB size guard; de-forked to a single awk pass per plan.
- `living-plan` / `writing-plans` / `orchestrator-briefing` / `IMPL-PLAN.md` template updated for the two-weight model and the run-record schema (one key per line).

### Security
- Hardening from a two-round, five-agent adversarial review (code-reviewer, architecture-guard, devils-advocate, security-auditor, Codex): fixed dead-on-arrival hook wiring (missing event arg); killed a run-record field-forgery vector (multi-key line splitter removed); canonical-path matching closes record-edit bypass via `../`/relative/symlink; `autonomy-gate` resolves repo-root so it cannot fail open from a subdirectory; deny-JSON built via `jq` (control-char safe); `AUTONOMY_BASE_COMMIT` charset-validated + `--end-of-options`; 1 MB DoS guards on all plan/record parsers. 142 adversarial tests green.

## [1.26.0] - 2026-07-01

### Added
- **Honesty invariant — tool-failure honesty, claim provenance, anti-hedge, materiality — across the whole plugin** (Tier 1 of the planning/autonomy/honesty modernization, spec `docs/specs/2026-07-01-planning-autonomy-honesty-design.md`). See [ADR-004](docs/adr/004-honesty-invariant-placement.md).
  - **Authoritative detail in `verification-gate`:** new `## Claim Provenance` section (TRUSTED / ATTRIBUTED / UNVERIFIED levels; anti-hedge as a load-bearing rule — verified facts stated as fact, WITHOUT disclaimers; research obligatory only for MATERIAL claims; mechanical citation rituals explicitly rejected) and `## When a Tool or Command Fails` (state the failure plainly; a failed check is not a passed check; "tool failed" ≠ "verified negative"). Namespaced "claim provenance" vs the pre-existing arch-doc provenance check.
  - **Compact 4-bullet block in every agent** (`agents/*.md`, byte-identical, right after `## Who You Are`) — the agent prompt is the only delivery channel guaranteed to reach delegated work. The materiality bullet (verify material claims if tools allow, else flag for the orchestrator) was added in review: without it a subagent could label a material claim UNVERIFIED and feel compliant (devils-advocate finding).
  - **`using-subteams` §4.1 pointer + Red Flags row** ("I'll smooth over the failed/empty tool result…"). `researcher` additionally maps its confidence scale to claim provenance (different dimensions, both required).
- **Rails delivery into subagents via the briefing channel.** New mandatory `Rails:` field in the orchestrator-briefing Complete Brief Template (conventions/architecture docs + active plan the subagent must read before acting) and a `Rails read:` acknowledgment line in the subagent output contract — a short quote of the applied constraint plus the diff file:line. Honestly documented as an attention prime + spot-check anchor (two cross-referable anchors), NOT a checkable guarantee — posture-tier by design. Output-contract enumerations in `subagent-prompt-design` and `agent-engineering` synced (review caught them contradicting the new mandatory field). See [ADR-006](docs/adr/006-subagent-rails-hook-deferred.md).

### Changed
- **Scoped autonomy re-sequenced to Tier 2** after a three-critic plan defense (devils-advocate + architecture-guard + Codex cross-model): every safety claim of the Tier-1 draft (non-blocking caps, self-classified failure classes, env "gate" nothing executable reads, no post-compaction re-hydration) was posture, not structure — shipping it would be confidence theater. Tier 2 builds autonomy ON the canonical Task Contract with machine-checkable enforcement (diff-based scope gate, blocking caps + total-run budget, fail-closed grant record, kill-switch). See [ADR-005](docs/adr/005-autonomy-resequenced-to-tier2.md). No autonomy semantics ship in 1.26.0; `executing-plans` and hooks are untouched.
- marketplace.json description corrected: 16 specialized sub-team agents (was stale "12").

## [1.25.0] - 2026-06-22

### Added
- **Autonomous mailbox delivery — peer messages reach promptless agents.** The 1.24.0 notifier fired only on `UserPromptSubmit` (interactive only); an agent running autonomously for hours never fires it. `coord-notify` now also runs on `PostToolUse` (autonomous agents call tools constantly), **throttled to one notice per newly-arrived message** via `coord.sh notify-due` (a per-instance `notify/<id>.last` timestamp marker — robust across `recv` clears). See [ADR-003](docs/adr/003-autonomous-mailbox-delivery.md).
  - **Polling discipline is the backbone** (skill §3.7): the hook is an assist; the guarantee is the orchestrator running `recv`/`roster` at coordination checkpoints (before claim, after a work unit, before the commit-lock) and sending a deliberate handoff when a unit unblocks a peer. Communication is a conscious act, never an automatic broadcast of output.
  - **Subagents are skipped** (`agent_id` present → no notice) so only the orchestrator is nudged. `UserPromptSubmit` keeps the always-show count (infrequent, wants reliability); `PostToolUse` uses the throttle.
  - **Known limitation:** notice granularity is one second — a burst of messages to one recipient within a wall-clock second notifies once; `recv` still returns all of them (the notice is only a doorbell).

## [1.24.0] - 2026-06-22

### Added
- **Mailbox notification — you no longer have to remember to `recv`.** A new `coord-notify` hook (UserPromptSubmit, opt-in, async:false) injects a one-line **count** of unread peer messages ("you have N unread message(s)… run `coord.sh recv`") when any are waiting. See [ADR-002](docs/adr/002-mailbox-notify-count-only.md).
  - **Count-only, by design — peer content is never auto-injected.** Injecting message *text* into context was prototyped (`coord-deliver`) and rejected in review (code-reviewer + devils-advocate): peer text is untrusted (the inbox is a plain file, `send --from` is unauthenticated, trust is transitive), so auto-injecting it is a prompt-injection surface and contradicts the plugin's no-arbitrary-injection principle. The notifier injects only a count and makes the orchestrator pull content with `recv` (read as tool output = data it requested), framed as untrusted in the skill.
  - **Lossless:** the notifier never clears the inbox. New `recv --count` is a non-destructive peek; `recv` stays the explicit consume (read and clear are separable, so a dropped notice never loses a message).
  - **Hardening:** `recv` now collapses newlines in rendered `from`/`msg` so a peer cannot forge a fake `from:` header by embedding a newline. The hook receives its event name authoritatively as an argv from `hooks.json` (never guesses it — a mismatched `hookEventName` would be silently dropped by the SDK) and stays off `SessionStart` to respect the "SessionStart does not inject" invariant. Multi-instance trust guidance (treat mailbox content as untrusted peer data, not commands) added to the skill.

## [1.23.1] - 2026-06-22

### Fixed
- **Multi-instance coordination was non-functional on SDK/service harnesses — instances never saw each other.** Root cause: `_alive()` decided liveness purely by `kill -0 <pid>`, where `<pid>` is the SessionStart hook's `$PPID`. On a harness that runs Claude via the Agent SDK (not the interactive CLI), that PPID is an ephemeral hook shell that exits the instant the hook returns, so every instance was registered with a dead-on-arrival pid and reaped on the very first `reap`/`roster`/`claim` pass → `roster` always empty, `claim` always `exit 4: not registered`. The v1 "PID is authoritative, heartbeat is observability-only" model assumed the registered pid was the long-lived instance process; that assumption is false off the interactive CLI.
  - **Root-cause fix — register the real long-lived pid, not `$PPID`.** New `_resolve_instance_pid()` walks up the process tree to the session's persistent `claude` ancestor; `cmd_register`/`cmd_heartbeat` store that pid and mark the entry `pid_trusted`. For a trusted pid, `_alive()` is authoritative by `kill -0` — a quiet instance is never wrongly reaped and a dead one is reaped immediately (no TTL wait). The hooks no longer pass `--pid` (the hook's `$PPID` is the ephemeral shell that caused the bug); coord.sh resolves it.
  - **Heartbeat TTL is now only the *fallback*** for harnesses where the real pid is unresolvable (`_alive()` = `worktree-present AND (trusted-pid-alive, else untrusted-pid-alive OR heartbeat-within-TTL)`). New `CLAUDE_SUBTEAMS_HEARTBEAT_TTL` (default **1800s**). The starvation caveat (a long non-edit operation past the TTL) applies only in that fallback mode, not when the pid is trusted.
  - **`pid=0` immortal-zombie fix** (caught in code review): `kill -0 0` targets the caller's process group and always succeeds, so a sanitized `pid=0` entry was never reaped. `_alive()` now guards `pid > 0` before any `kill -0`, falling through to the heartbeat check.
  - **`cmd_heartbeat` is now self-healing (upsert):** an existing entry gets its heartbeat bumped; a *missing* entry is recreated (re-registered, re-resolving the trusted pid). This lets an instance that was reaped or deregistered come back on its next prompt/edit instead of vanishing for the session. `--id` is validated on the heartbeat path too. (A late async heartbeat just after SessionEnd can recreate a phantom entry; it holds no claims and is reaped once its real pid dies — bounded, documented in-code.)
  - **Deregistration moved from `Stop` to `SessionEnd`** (`hooks/coord-stop` → `hooks/coord-session-end`). `Stop` fires at the end of *every assistant turn*, so the old wiring released all of an instance's claims and deregistered it after every turn — claims could not survive across turns. `SessionEnd` fires once at real session end; if a harness never emits it (or on crash), a trusted-pid instance is still reaped immediately on process death, and an untrusted one via TTL.

## [1.23.0] - 2026-06-17

### Added
- **`multi-instance` skill + `scripts/coord.sh` — opt-in coordination for several Claude Code instances on one machine/one repo** (Idea 3 of the 3-idea modernization, spec `docs/specs/2026-06-17-multiinstance-coordination.md`). Portable and deliberately **NOT** coupled to Claude Code's native agent-teams (so it survives onto other harnesses); file-based (flock + `jq` JSON + per-instance inbox), zero new runtime deps beyond `jq`. **Scope deliberately reduced** after a plan-defense review (agent-architect + devils-advocate): this v1 is registry + advisory file claims + a global commit-lock + a fire-and-forget mailbox + heartbeat. Deferred by design: shared task ledger, hooks-as-quality-gates, SQLite backend, fencing tokens, and any PreToolUse "enforcement" hook (claims are honest advisory coordination, not OS-enforced locks).
  - **`scripts/coord.sh`** — subcommands `init/register/deregister/heartbeat/roster/reap/claim/release/claims/send/recv/commit-lock`. Liveness is authoritative by **PID** (`kill -0`) + worktree existence on this single host — a PID-alive instance is never reaped on a stale heartbeat (heartbeat is recorded for observability only; PID reuse is an accepted rare gap). Claim is an **atomic claim-or-reject under flock** and requires a registered live instance (an unregistered claimant fails loudly, never silently void). Orphan claims (holder no longer live) are pruned on reap; a corrupt/unparseable ledger **aborts** the prune rather than wiping all claims. `recv` tolerates a malformed inbox line (skips it, keeps the rest). `--id`/`--to` are validated (no path traversal); `--pid` must be numeric. Coord dir keyed by `git --git-common-dir` (with a `cksum` fallback if `md5sum` is absent) so all worktrees of one repo share one registry.
  - **Opt-in gate `CLAUDE_SUBTEAMS_MULTI_INSTANCE`** — `coord.sh` and every new hook branch no-op (early `exit 0`) when unset, so single-instance sessions are unaffected. (The one non-zero cost is the existing hooks' extra gated `jq`/heartbeat line; no new always-on PreToolUse hook was added.)
  - **Hook lifecycle wiring:** SessionStart registers + reaps + injects a `[subteams:multi-instance]` awareness line (you are instance `<id>`, the live roster, the claim-before-edit protocol, the `GIT_OPTIONAL_LOCKS=0` tip); UserPromptSubmit + PostToolUse refresh heartbeat; a **separate** Stop hook (`hooks/coord-stop`) deregisters + releases claims independently of the doc-enforcement Stop hook (so it is not skipped when that one `exit 2`s). Crash/OOM cleanup falls to PID-based reap.
  - **2–3 instance cap** on ≤4 GB hosts surfaced in the skill (lived OOM lesson). Wired references in `using-subteams` (§10) and `orchestrator-briefing` (pre-claim files before dispatching a subagent).

## [1.22.0] - 2026-06-17

### Added
- **`living-plan` skill — a single multi-level plan-of-record for multi-package / contracted work** (Idea 2 of the 3-idea modernization, spec `docs/specs/2026-06-17-living-plan-ledger.md`). Solves the "real plan scattered across estimate + BACKLOG + specs, acceptance-readiness invisible at a glance" problem. The artifact is a matrix that rolls up: `package → TZ section → acceptance criterion → status (DONE/WIP/TODO/BLOCKED) → blocker/owner`, in `docs/plans/active/IMPL-PLAN-<slug>.md`.
  - **Scope-gated:** mandatory ONLY for ≥2 packages OR a TZ with acceptance clauses; single-feature work keeps using the brief `writing-plans` plan (no bureaucracy on small tasks).
  - **`templates/IMPL-PLAN.md`** — starting template with the `> STATUS: TEMPLATE — not yet populated` sentinel and the status-token convention.
  - **`scripts/check-plan.sh`** — mechanical validator: sentinel removed, Rollup table present, every checklist item carries a recognized **trailing** status marker (`— DONE/WIP/TODO/BLOCKED`, or `TBD` for an unresolved criterion). Exit 0 when valid OR when no plan-of-record exists (it is optional — absence is never a failure); exit 1 when a present plan is malformed. Evidence, not self-attestation. Hardened in pre-publish review: status matched as a trailing marker (not anywhere in prose), `TBD` recognized so a faithfully-authored unresolved criterion validates, and a final line without a trailing newline is checked.
  - **In-context authorship discipline** (same as architecture-capture): acceptance criteria are authored from the real estimate/TZ, never fabricated — unknowns marked `**TBD — unresolved**`.
  - Wired into `writing-plans` (author the plan-of-record for qualifying work) and `executing-plans` (flip criterion status + recompute Rollup as tasks close). README skills roster updated.

## [1.21.0] - 2026-06-17

### Changed
- **Doc-freshness gate now covers the doc map and tightens the feature-class tracker rule** (Idea 1 of the 3-idea modernization, spec `docs/specs/2026-06-17-living-plan-ledger.md` / plan `docs/plans/active/2026-06-17-three-idea-modernization.md`). Closes a confirmed gap: a commit of "code + a new spec" passed the freshness checks silently because any `.md` touch counted as "docs remembered", so the doc map quietly lagged every new spec.
  - **`hooks/session-end-reminder`**: detects when a changeset adds a **new** doc under `docs/specs/` or `docs/adr/` (added / untracked / renamed-in, via `--untracked-files=all` so a fully-untracked parent dir doesn't hide it; path parsed from column 4 so spaces don't truncate it) while the project's **doc map** is left untouched, and emits a **non-blocking** reminder. The doc map is auto-detected from common names (`docs/INDEX.md`, `INDEX.md`, `docs/SUMMARY.md`, `mkdocs.yml`) or set via `CLAUDE_SUBTEAMS_DOC_MAP`; **when no doc map exists the hook stays silent** (never nags a project to invent one — the plugin's own repo has no INDEX.md and must not be flagged). The new-doc scan and the map-updated check read from one shared all-untracked listing for consistency. Emitted once before the case logic, so it fires regardless of classification and never changes the exit code. Existing Case A–D behavior (breaking-signal block, 2-attempt loop guard) is untouched.
  - **`skills/doc-quality-gate/SKILL.md`**: new section 2.5 "Cross-cutting: doc-map freshness" — a new tracked doc (spec/ADR) requires a doc-map entry regardless of class, explicitly reconciled with Class 1 ("none" governs the code, an added doc still owes a map entry), and a no-doc-map project is exempt. Class 2 (Feature add) now asks for CHANGELOG on user-visible/release-relevant features **and** a BACKLOG status update when the work was tracked (was "BACKLOG *or* CHANGELOG"; not over-mandated to "always"). Added Quick-Reference note, two Red Flags, Critical Rule 6.
  - Deliberately a reminder, not a block: scoped to *new* spec/ADR files and only when a doc map exists, to avoid false positives on doc-light, spec-editing, or map-less projects.

## [1.20.0] - 2026-06-15

### Changed
- **Cross-review reasoning effort now delegates to Codex's own config instead of the plugin parsing it.** Reverses the `awk`-based config detection shipped in 1.19.0. The effort flag is passed **only** when `CROSS_REVIEW_EFFORT` is set; otherwise nothing is passed and Codex resolves effort from its own config natively (`model_reasoning_effort`, profile-scoped keys, BOM — Codex parses its own TOML correctly). This is now genuinely symmetric to the `MODEL_FLAG` / `CROSS_REVIEW_MODEL` idiom: `[ -n "${CROSS_REVIEW_EFFORT:-}" ] && EFFORT_FLAG=(-c model_reasoning_effort="$CROSS_REVIEW_EFFORT")`. Applied at all 5 invocation sites (`gpt-code-reviewer` ×2, `gpt-devils-advocate`, `cross-review` skill `/rescue` + generic); policy text, "Why this matters", maintenance note, Critical Rules 1/2/7, and both output-contract Notes lines updated.
- **Why the reversal:** a full cross-model review of 1.19.0 (Claude + GPT-5.5 critics, the dimension this very change governs) converged on the `awk` heuristic being a leaky abstraction — it reimplemented a fragment of Codex's TOML/profile resolution in shell, producing real defects: a UTF-8 BOM or a `[profile.*]`-scoped key could silently mis-detect and either suppress or wrongly inject the `high` fallback, and the heuristic was copy-pasted across 5 sites. Letting Codex own value resolution removes that entire defect class. **Behavior change:** there is no longer a plugin-side `high` floor — if neither `CROSS_REVIEW_EFFORT` nor a Codex config effort is set, Codex runs at its own default. To guarantee deep reviews, set `model_reasoning_effort = "high"` (or higher) in `~/.codex/config.toml` (Critical Rule 2). For users with effort already configured (e.g. `xhigh`), the critics now inherit it exactly as Codex resolves it.

## [1.19.0] - 2026-06-15

### Changed
- **Cross-review reasoning effort is now config-driven with a `high` fallback** (was hard-forced to `high`). Precedence at every Codex invocation site: `CROSS_REVIEW_EFFORT` env var → a **top-level** `model_reasoning_effort` in `~/.codex/config.toml` (`$CODEX_HOME` honored) → `high` fallback. This makes effort symmetric to how model selection already works (`MODEL_FLAG`): the critics inherit a higher effort (e.g. `xhigh`) straight from the user's Codex config instead of being capped at `high`, while still guaranteeing at least `high` when neither the env var nor the config specify one — so cross-review never silently degrades to Codex's shallow bare default. Applied identically to all 5 invocation sites: `gpt-code-reviewer` (prompt + `review --base` modes), `gpt-devils-advocate`, and the `cross-review` skill's `/rescue` + generic escape-hatch blocks. Policy text, Critical Rules 1/2/7, the maintenance note, and both agents' output-contract Notes lines updated to match.
  - **Detection is a presence check, not a full TOML parse** (an `awk` scan that stops at the first `[section]` header). Known limitation, documented in the skill: an effort key scoped under a `[profile.*]`/`[model_providers.*]` section — or a config saved with a UTF-8 BOM — is not detected and triggers the `high` fallback. Set `CROSS_REVIEW_EFFORT` explicitly if you rely on a profile-scoped effort. Reviewed by Claude `code-reviewer` + cross-model `gpt-code-reviewer` (which both flagged the original section-blind `grep`; narrowed to top-level `awk` in response). The empty-array-under-`set -u` exposure is pre-existing and identical to the established `MODEL_FLAG` idiom, so left consistent rather than diverged.

## [1.18.0] - 2026-06-11

### Added
- **Architecture capture → projection → mechanical gate.** Closes the gap where architectural decisions made during `brainstorming` never landed in `docs/ARCHITECTURE.md`/`docs/CONVENTIONS.md` — those files stayed template stubs while structural work proceeded against them. New flow: each accepted architectural decision is captured **during the interview** as an ADR (`adr-tracker`) + a `decision-context` block; then the orchestrator, **in-context** (it holds the dialogue — never a fresh-context subagent), projects those records into `ARCHITECTURE.md` + `CONVENTIONS.md` with ADR provenance links. Unresolved items are marked `**TBD — unresolved**`, never invented. NO new agent — the fix is capture semantics + a mechanical gate, not labor. (Two adversaries, Claude `devils-advocate` + cross-model `gpt-devils-advocate`, converged: a fresh-context author reconstructing decisions from a lossy brief produces "authoritative-looking fiction", and these docs are load-bearing state `architecture-guard` reads as truth — so a wrong doc poisons the validator.)
- **`scripts/check-arch-docs.sh`** — mechanical evidence script: scans `docs/ARCHITECTURE.md` + `docs/CONVENTIONS.md` for stub markers (sentinel `> STATUS: TEMPLATE — not yet populated`, `<PLACEHOLDER>`, `<STACK>`, etc.), exit 0 = populated, exit 1 = stub markers remain (prints which). Provides evidence, not self-attestation. (Authored under Task A.)
- **using-subteams Full Pipeline Step 4.5 — Architecture-Capture Gate (Critical Rule 24).** Greenfield and non-trivial structural work does NOT enter IMPLEMENT until `check-arch-docs.sh` passes AND every non-obvious architectural choice traces to an ADR. **Scope is strict** — greenfield + new module / new layer / dependency-direction change / new external integration ONLY; NOT every Full-pipeline task, NOT logic-only features, bug fixes, or in-module refactors. Invoked inside the pipeline, never as a global commit hook — by design it does not fire on small changes (bureaucracy was the explicit failure mode the adversaries flagged). New `user-prompt-check` hook branch emits a `[subteams:scope]` advisory on greenfield/structural signals.

### Changed
- **brainstorming** — new "Architecture Capture" section + step-7 branch: capture-at-decision (ADR + decision-context block during the interview), then orchestrator in-context projection into the arch docs with provenance links; stub markers removed only once a section holds a real decision or `**TBD — unresolved**`. Capture at the moment of decision, never reconstruct later.
- **project-scaffold** — Step 4 handoff now states explicitly that scaffolded `ARCHITECTURE.md`/`CONVENTIONS.md` are stubs that MUST be populated through the brainstorming capture flow before structural implementation; references `check-arch-docs.sh` and Rule 24.
- **verification-gate** — new "Architecture-Doc Check" section + Common-Failures row: for structural/greenfield work, run `check-arch-docs.sh` and paste the output as evidence (not on your word); spot-check ADR provenance.
- **using-subteams** — `Full + Architecture` pipeline row extended (greenfield + gate); skill version 1.7.0 → 1.8.0.

## [1.17.1] - 2026-06-11

### Fixed
- **Canonical update flow.** `scripts/update.sh`, the README/CHEATSHEET "Update" sections, and the `llms-install` already-installed branch documented only `claude plugin marketplace update articortex` — which refreshes the marketplace catalog but does NOT move the version-pinned installed plugin, so users stayed on the old version. The canonical Claude Code update is **two steps**: `claude plugin marketplace update articortex` then `claude plugin update claude-subteams@articortex` (interactive: `/plugin marketplace update articortex` → `/plugin update claude-subteams@articortex` → `/reload-plugins`). `update.sh` now runs both. No plugin behavior changed — docs/tooling only.

## [1.17.0] - 2026-06-11

### Added
- **Two agentic-quality specialists.** `prompt-engineer` (opus) authors and optimizes prompts, system prompts, and tool/skill instructions — context-first, eval-driven, hands off to `prompt-evaluator`. `agent-architect` (opus) designs subagents and multi-agent systems — boundaries, orchestration topology, tool scoping, contracts — applying the `agent-engineering` and `subagent-prompt-design` methodology. Until now those skills existed as *knowledge* but there was no specialist *persona* to dispatch for authoring/design (only `prompt-evaluator`, which tests). Agent count 14 → 16.
- **using-subteams §6.5 — Agentic & Prompt Work (mandatory wiring).** When the task is building/editing agents, system prompts, skills, tool definitions, MCP servers, or multi-agent systems, the pipeline now mandates the agentic skills (`agent-engineering` + `subagent-prompt-design` + `prompt-evaluation`, treated as core not specialist — they do not count against the 3-skill cap) and the Author → Evaluate → Iterate loop (agent-architect/prompt-engineer produce, prompt-evaluator proves). Skipping the agentic specialists on agentic work is now a process failure (Critical Rule 22). New Scope-Detection row + `user-prompt-check` hook branch surface agentic work automatically.
- **using-subteams §6.6 — Change Verification gate (every pipeline above Lightweight).** Before declaring done, confirm with EVIDENCE (not memory) that required gates ran: reviews happened and findings were addressed, tsc/lint/tests are actually green, docs updated per `doc-quality-gate`. Skipped gates must be stated explicitly, never presented as passed. Critical Rule 23.
- **project-scaffold — Retrofit mode (§8).** The skill now has two modes: *Init* (empty dir, unchanged) and *Retrofit* (existing project with source code but missing/weak docs). Retrofit is additive and non-destructive: audits which standard docs are present/stub/substantive, infers real values from the repo (never fabricates), fills only gaps, and never overwrites populated docs without asking. Step 2 now routes empty→Init, source-present→Retrofit instead of aborting. New `session-start` hook signal flags a source project with < 2/5 core docs.

### Changed
- **Review is required for every logic change, calibrated by weight.** Lightweight pipeline is now reserved for *zero-logic* mechanical edits (rename, typo, import, formatting); the moment a change touches behavior it escalates to Standard. Standard review is calibrated: **code-reviewer always**, plus **devils-advocate for non-trivial logic** (multi-file, branching, contract/shared-state, or any uncertainty). A single isolated one-liner gets a reviewer but not an adversarial challenger; substantial logic gets both. Closes the gap where small logic changes shipped unreviewed without imposing two opus agents on every typo-adjacent fix. Critical Rule 21; Red Flags, executing-plans gate, and README roster note updated (devils-advocate is no longer "Full pipeline only").
- **agent-engineering / subagent-prompt-design** cross-reference the new specialist agents (rulebook → execution handoff).
- **Roster sync** across README, INSTALL, llms-install, templates/claudemd-snippet, docs/CHEATSHEET (16 agents), and using-subteams §2.
- using-subteams skill version 1.5.0 → 1.7.0.

## [1.16.1] - 2026-06-01

### Added
- **llms-install.md: optional repair appendix.** A non-mandatory section so an AI agent handed the install protocol can also REPAIR a legacy/broken install — detect a corrupted marketplace list or a stale pre-v1.14 `bn-skn` local registration, remove it (CLI branch when `/plugins` works; manual JSON-edit branch with backups when it's dead), then install cleanly. Mirrors `docs/CHEATSHEET.md` but inline in the agent protocol, with explicit "touch only the bn-skn entries, never blanket-delete" safety.

## [1.16.0] - 2026-06-01

### Added
- **verification-gate: visual verification.** Compilation and tests prove code RUNS, not that it LOOKS right. Added a "Visual Verification" section: when work produces a visual artifact (UI page, component, landing page, rendered diagram, generated image, chart), verification MUST include viewing a screenshot and JUDGING quality — aligned / readable / polished, not merely regression-free — and fixing what looks wrong before claiming done. Wired into the Gate Function (new step 7), the Common Failures table, and the skill description. If the artifact genuinely cannot be seen (headless env, no screenshot tooling), that must be stated explicitly, never silently claimed complete. Capture via `ui-testing` / Playwright / chrome-devtools; structured quality pass via `design-qa`.

## [1.15.0] - 2026-06-01

### Added
- **using-subteams: Specialist Skill Catalog** — Section 5 now lists all 53 skills grouped by category (planning, quality, architecture, agents/authoring, domain/stack, docs, research, process). Most specialist skills are invoked by domain relevance (the 1% Rule), not via cross-references — so the catalog is the discovery surface that tells the orchestrator the full arsenal exists, not just the skills referenced from elsewhere. (Fixes the gap where ~15 domain/specialist skills were findable only by description, never named in the methodology.)

### Changed
- **project-scaffold wired into the spec → plan → implement process.** Now creates `docs/specs/` (where `brainstorming` writes design specs), and Step 4 explicitly hands off the spec/plan flow for a new project: `brainstorming` (spec → `docs/specs/`) → `writing-plans` (plan → `docs/plans/active/`) → `using-subteams` (implement). Previously the scaffold built the doc skeleton but didn't connect it to spec-writing — a fresh project landed with no clear "now write the spec" next step.

## [1.14.2] - 2026-06-01

### Fixed
- **using-subteams agent roster** — the two GPT critics (`gpt-code-reviewer`, `gpt-devils-advocate`) were wired into the pipeline (Full Pipeline Step 6 cross-model layer, Standard review) but were MISSING from the Section 2 "Default Agents Quick Reference" table. Added them as #13-14 (model/tools/when-to-spawn/output) plus a cross-model note clarifying they are optional and Codex-gated. The roster now matches reality (14 agents) and the README agents table — orchestrators reading the methodology see the full team.

## [1.14.1] - 2026-06-01

### Changed
- **Docs freshness pass.** Removed the stale hardcoded "12 specialized agents" count from the activation snippet (source `templates/claudemd-snippet.md` + its copies in README / INSTALL / llms-install, and the `using-subteams` description) — now reads "specialized sub-team agents", and the agent enumeration is extended to all 14 (added `gpt-code-reviewer`, `gpt-devils-advocate`). Actualized `docs/plans/active/2026-05-02-full-audit-overhaul.md` (counts 9/46 → 14/53; C1-C3 marked resolved by the v1.14.0 marketplace migration; C4/I1-I6/A1-A6 remain open backlog). Historical snapshots (`docs/DONE.md`, CHANGELOG history) intentionally left intact.

## [1.14.0] - 2026-06-01

### Changed
- **Distribution migrated to a proper GitHub marketplace.** Added `.claude-plugin/marketplace.json` (marketplace `articortex`, plugin `claude-subteams`, source `./`). Install is now the official flow — `/plugin marketplace add bn-skn/claude-subteams` then `/plugin install claude-subteams@articortex` — instead of a bash script that hand-edited Claude Code's global JSON state. This kills the fragile installer whose fabricated `source: "local"` registration became invalid in current Claude Code and corrupted the marketplace list. `install.sh` / `update.sh` / `uninstall.sh` are now thin CLI wrappers (~660 → ~210 lines total) that never touch `known_marketplaces.json` / `installed_plugins.json` / `settings.json`. Private repo works with the user's git/gh credentials (`gh auth setup-git` or `GITHUB_TOKEN`); the repo stays private — no public listing required.
- **llms-install / llms-uninstall / INSTALL / README** rewritten to the marketplace flow: layout-agnostic verification via `claude plugin list` (no hardcoded install paths), an upgrade note to remove the legacy `bn-skn` local clone, and the activation snippet embedded directly in the installer.
- **README cross-review entry** corrected — runs the full critic set by default (2 Claude + 2 GPT when Codex is available), not the old "1 GPT call / deep mode" split (that was removed in v1.12.1).

## [1.13.0] - 2026-06-01

### Changed
- **cross-review — native default model.** GPT critics no longer hardcode `gpt-5.5`. By default they pass NO `-m` flag, so Codex uses whatever model the Codex CLI is configured to use (`~/.codex/config.toml`) — upgrade the model natively in Codex and the critics inherit it with zero plugin edits. `CROSS_REVIEW_MODEL` optionally pins a specific model. Reasoning effort still defaults to `high` (Codex's own default is "none", which yields shallow reviews).

### Added
- **cross-review — run any agent through GPT (opt-in).** Beyond the two standing GPT critics, any specialist role (security-auditor, test-engineer, architecture-guard, design-critic, …) can be cross-checked on Codex/GPT via the same generic invocation pattern, on explicit request.
- **using-subteams — cross-model review wired into the pipeline.** Full-pipeline Step 6 now also dispatches `gpt-code-reviewer` + `gpt-devils-advocate` alongside the Claude reviewers when Codex is available (4 critics: 2 Claude + 2 GPT); falls back to Claude-only when Codex is down. Standard-pipeline review can optionally add the GPT reviewer. Never blocks the pipeline.

## [1.12.1] - 2026-06-01

### Changed
- **cross-review** — removed the quota-saving "default 1 GPT call / deep mode" split. `/cross-review` now dispatches the FULL critic set by default — both Claude critics (`code-reviewer` + `devils-advocate`) AND both GPT critics (`gpt-code-reviewer` + `gpt-devils-advocate`) — for complete cross-model coverage. Quota guidance reworded from a rationing constraint to awareness-only: run all critics whenever cross-review fires; pause Codex only if the human reports interactive ChatGPT being throttled (a reaction to a real signal, not a pre-emptive cap). Dropped the one-attempt-per-`/rescue`-session cap (no-auto-retry-on-failure remains, for reliability not rationing).

## [1.12.0] - 2026-06-01

### Added
- **cross-model review** — a second critic on a DIFFERENT model (OpenAI Codex / GPT-5.5) to break Claude's model-monoculture blind spots.
  - **gpt-code-reviewer** + **gpt-devils-advocate** agents — shell out to `codex exec` (read-only sandbox) for cross-model code review and architectural challenge. Paired with the Claude critics but with deliberately ORTHOGONAL prompts (concurrency / numeric / platform / spec-drift bugs; abstraction / contract / failure-model challenges) so the second model adds coverage instead of echoing Claude. Prompts are open-ended ("report anything material," not a closed checklist) with an `other_findings` channel for independent discoveries.
  - **cross-review skill** — `/cross-review` (Claude + GPT critics in parallel, merged by a deterministic escalation rule + an intersection heuristic with severity normalization) and `/rescue` (Codex diagnoses a stuck bug, read-only, human implements). Default mode = ONE GPT call to preserve ChatGPT Plus quota; deep mode = two, reserved for security-critical / breaking / new-service reviews.
  - **Model/effort policy:** strongest model at high reasoning effort (`gpt-5.5` + `model_reasoning_effort=high`), configurable via `CROSS_REVIEW_MODEL` / `CROSS_REVIEW_EFFORT` env vars — a single override point for both agents. This is deliberate: Codex defaults to NO reasoning effort, which yields shallow quick-scan reviews.
  - Graceful and safe: availability-checked before every call, never blocks the main pipeline when Codex is down, one attempt per call (shared quota), read-only sandbox always. Verified working from the dev environment (Codex CLI 0.135.0, gpt-5.5 at high effort).

## [1.11.0] - 2026-06-01

### Added
- **llms-install.md** — AI-readable installation protocol. A user hands the file to a coding agent ("@llms-install.md install this plugin"); the agent runs pre-flight capability/dependency checks, executes the installer (curl one-liner or clone path), verifies the JSON state, and reports. Designed for honesty over a happy path: declares required harness capabilities (shell / outbound network / process-substitution) up front, treats a `<()` syntax error as "use the clone path" rather than an install failure, gates on already-installed state (fresh-install vs re-run), reports "files installed — functionally unverified" instead of overclaiming (functional confirmation is the post-reload smoke test), and surfaces installer `WARNING:` lines verbatim.
- **llms-uninstall.md** — companion uninstall protocol: confirm installed → run uninstall.sh → verify removal across all three state files + the plugin directory → report.

### Changed
- **README** — added an "Install via an AI agent" subsection pointing to llms-install.md.

## [1.10.0] - 2026-06-01

### Added
- **doc-quality-gate skill** — model-side change classifier (cosmetic / feature / architectural / breaking) with per-class documentation requirements and doc-agent dispatch rules. Maps the hook's file signals to a class, then defines what docs each class needs. Delegates decision-block format and field discipline to `decision-context` (no duplication). Includes an honest scope note: the hook reminds via file signals, it does not verify documentation content — real breaking-change verification is the doc-agent audit plus judgment.
- **session-end-reminder hook — breaking-signal escalation.** The Stop hook now detects two reliable, asymmetric file signals — deletions (`git status D`) and schema/migration files (`migrations/`, `.sql`, `.prisma`, `schema.`) — and escalates its enforcement message to the full breaking-change checklist (CHANGELOG + descriptive rewrite + decision block + migration guide + doc-agent audit). Deliberately NARROW: routine additive signals (dependency manifests, new routes, `.proto`, `plugin.json`) do NOT trigger escalation — they flow through the standard reminder — to avoid false-positive fatigue that would push users to disable the hook entirely. Escalation also fires in the code+docs case when `CHANGELOG.md` is missing. Escape hatch (`CLAUDE_SUBTEAMS_SKIP_DOC_CHECK=1`) and the 2-attempt cap are unchanged.

### Changed
- **doc-agent** — added a third mode: breaking-change audit. Verifies that a breaking/architectural change has all required artifacts present and current: migration guide (if integrations break), API/contract docs, CHANGELOG entry, rewritten (not appended) descriptive section, and a decision-context block with non-empty Alternatives and Risks.

## [1.9.0] - 2026-06-01

### Added
- **live-research skill** — keeps the orchestrator and agents from coding against stale training-data knowledge of fast-moving APIs. Two command surfaces (`/research <question>`, `/whatsnew <library> [N months]`) plus a source-priority ladder (Context7 → Firecrawl → WebSearch → Serper) with graceful degradation. Architecture: the ORCHESTRATOR (main window, which holds MCP tools) fetches Context7/web docs and injects them into the researcher's brief as a `[Live Docs]` block — the dispatched researcher agent synthesizes them (it cannot call MCP tools directly, by tool-allowlist design). Portable: never hardcodes a Context7 MCP prefix; degrades to web sources when Context7 is absent.

### Changed
- **researcher agent** — Process step 3 now consumes Context7 docs injected via its brief (orchestrator-fetched) before generic web search, instead of attempting MCP calls it cannot make.
- **systematic-debugging** — added a category-gated live-research trigger: failures crossing a library/SDK/external-API boundary run live-research at Phase 1 (verify the API model is current before forming more hypotheses); internal-logic bugs (null, type, control flow, race) skip it and proceed straight to architecture questioning. Prevents wasting an opus research pass on bugs that were never API-knowledge issues.

## [1.8.0] - 2026-06-01

### Added
- **project-scaffold skill** — interactive wizard that bootstraps a brand-new project's documentation/config skeleton from one command. Gathers project parameters (name, goal, stack, frameworks, persistence, external APIs, build/test/lint/run/dev/install commands, repo URL, license) and assembles `CLAUDE.md`, `README.md`, `.gitignore`, `docs/SYSTEM.md`, plus `docs/plans/{active,completed}/` and `docs/adr/` seeds — reusing the existing `templates/*` for CONVENTIONS/ARCHITECTURE/BACKLOG/CHANGELOG/ADR. Safety: `ls -A` empty-directory check with a benign-file allowlist (`.git`, `.gitignore`, `LICENSE`, `README.md`, `.github`, `.DS_Store`) that never clobbers existing files, and a hard abort on real source/config (`package.json`, `pyproject.toml`, `go.mod`, `src/`, source files). Complements — does not overlap — the `scaffolding` skill: project-scaffold bootstraps a whole new project once; `scaffolding` adds components repeatedly. First of the v1.8 line, shipped incrementally.
- **templates/project-init/** — new bootstrap templates: two-layer `SYSTEM.md` (living system description + append-only decisions journal in the `decision-context` block format), a full project `CLAUDE.md`, a `README.md`, and a stack-agnostic `dot-gitignore` covering Node/TypeScript, Python, Go, OS, and editor artifacts.

### Changed
- **scaffolding** — "Project docs" Quick Reference row now points to the `project-scaffold` skill (single source of truth for initial project docs); added a "use project-scaffold first" note to When-to-Use to prevent trigger collision.
- **templates/ARCHITECTURE.md** — fixed the Related ADRs link from `docs/adrs/001-title.md` (plural, nonexistent) to `docs/adr/000-adr-template.md`, matching the directory the scaffold creates.

## [1.7.1] - 2026-05-21

### Fixed
- **install.sh**: marketplace description created by the install script said "9 specialized sub-team agents" — stale since v1.3.0 (developer) and v1.5.0 (ui-tester, improvement-agent). Now reads "12 specialized sub-team agents", matching reality. Cosmetic — does not affect install behavior, only the description text written to the user's local `marketplace.json`.

## [1.7.0] - 2026-05-20

### Added
- **session-end-reminder hook — now enforcing.** Smart Stop hook that detects unstaged code changes in the working tree and blocks `Stop` (exit 2) when non-doc files changed without any `*.md` updates. Behavior:
  - No changes / only docs / lock files → silent pass.
  - Code + docs both changed → soft reminder to confirm Decision-context block.
  - Code without doc updates → block with explicit instructions referencing the `decision-context` skill.
  - Counter resets on each new commit (HEAD change). After 2 enforcement attempts in the same HEAD state, allows stop with audit warning (prevents infinite loops if model cannot comply).
  - Not a git repo → soft checklist only.
- **CLAUDE_SUBTEAMS_SKIP_DOC_CHECK env var** — escape hatch to disable doc-enforcement for scratch / experimental work, CI contexts, or legitimate skip cases. Documented in `README.md` under "Configuration".
- **decision-context skill — new "End-of-Work Cycle" section.** Explains the start-of-work / during / end-of-work cycle for cases when no commit is happening (research, planning, debugging). Documents the Stop hook backstop and escape hatch. Adds two new Red Flags: stale descriptive docs, repeated Stop hook blocks.
- **decision-context skill — checklist for descriptive docs.** Step 4 of Workflow now mandates updating the descriptive part of the docs (top of `SYSTEM.md` or equivalent) by overwriting when affected, not just appending to the journal. "Stale descriptive docs are worse than missing ones."

### Changed
- **README.md** — Stop hook row in the Hooks table now describes enforcement behavior. New "Configuration" section documents `CLAUDE_SUBTEAMS_SKIP_DOC_CHECK` and the full Stop-hook decision tree (no changes / docs only / code + docs / code only / not a repo / escape hatch active). Lists neutral files that never trigger enforcement.

## [1.6.0] - 2026-05-20

### Added
- **decision-context skill** — mandatory "decision context" block for every non-trivial change documented in `SYSTEM.md`, `CHANGELOG.md`, session journals, or postmortems. Five fixed labels: Decision / Why / Alternatives / Risks / Linked. Lightweight everyday companion to `adr-tracker` (which remains reserved for project-defining choices). Includes good/bad examples, field discipline, workflow, and red flags. Future-self insurance against cargo-cult and lost context six months later.
- Skill count: 48 → 49.

### Changed
- **git-workflow** — clarified commit-body rule. Was: "Body explains WHY, not WHAT". Now: for non-trivial commits the body MUST mirror the decision-context block from the project's decisions journal (cross-link to `decision-context` skill). Cosmetic / patch-bump commits still get a one-line body.
- **plugin.json** — bumped version `1.4.2` → `1.6.0` (was out of sync with CHANGELOG which already documented 1.5.0; resyncing in this release).

## [1.5.0] - 2026-05-11

### Added
- **ui-tester agent** (sonnet) — browser-based UI/E2E testing via Playwright CLI (not MCP). Takes screenshots, clicks buttons, fills forms, evaluates visual results. Works locally and generates CI-ready `.spec.ts` test files. Two modes: ad-hoc quick checks and standard test suite generation. Write access restricted to test files and config only — never touches source code.
- **improvement-agent** (opus) — proactive codebase analyst. Examines 7 dimensions: code health, dependency health, test coverage gaps, architecture drift, performance signals, log/error patterns, developer experience. Returns prioritized proposals (P0-P3) with file:line references. Read-only — never writes code. Explicit Bash constraints: forbidden commands documented.
- **ui-testing skill** — dispatch protocol for ui-tester agent with 3 testing levels (quick check, standard, full E2E). Includes CI integration template for GitHub Actions, token budget guidelines, and brief template.
- **codebase-improvement skill** — dispatch protocol for improvement-agent with 3 analysis modes (quick scan, standard, deep audit). Includes integration patterns and developer agent chain.
- Agent count: 10 → 12. Skill count: 46 → 48.

### Changed
- **executing-plans** — added UI/E2E testing and codebase analysis to Model Selection Guide. Added ui-tester as optional quality gate after UI changes.
- **verification-gate** — added "UI intact" row to Common Verification Failures table (screenshot comparison as evidence).
- **using-subteams** — version bumped to 1.5.0, description updated to 12 agents, improvement-agent model corrected to opus.

## [1.4.2] - 2026-05-03

### Fixed
- writing-plans: removed phantom "worktree created by brainstorming" reference
- finishing-branch: cleanup scope now correctly includes Options 1, 2, and 4
- brainstorming HARD-GATE: scoped to brainstorming phase only (no longer conflicts with pipeline skip)
- executing-plans + subagent-driven-dev: worktrees changed from REQUIRED to recommended
- brainstorming + writing-plans: directories created if they do not exist


## [1.4.1] - 2026-05-03

### Added
- **Standard pipeline** between Lightweight and Full: Plan → Branch → Implement → Single Review → Test → Commit → Merge. For moderate tasks (3-8 files, single-module).
- **Branch rule**: main = production, all development in feature branches. Worktrees for parallel subagent work.
- **Triple Review conflict resolution**: project conventions > general practices, structural > tactical, approach-level challenges escalate to user.
- **Brainstorming degradation clause**: after 3 non-converging rounds, summarize and offer to move forward.

### Changed
- "Maximum 3 skills" clarified to mean specialist skills on top of pipeline core.


## [1.4.0] - 2026-05-03

### Added
- **Interview-based brainstorming** — phased dialogue (Purpose → Context → Deepening) replaces old question-dump approach. No artificial limit on rounds; stop criterion is quality of understanding.
- **Orchestrator self-escalation** (Section 9) — orchestrator must escalate to user when facing blockers, impossible constraints, or decisions outside authority. Not just subagents.
- **Silent substitution prevention** — new Red Flag + Critical Rules #19-#20: never silently switch from an agreed approach. Present obstacle and options, let user decide.

### Changed
- Brainstorming skill rewritten: interview process with phases, per-round summaries, readiness checklist
- Section 7 (Dynamic User Interviewing): removed artificial "max 3 rounds" limit, aligned with brainstorming interview philosophy
- Section 9 renamed from "Subagent Escalation to User" → "Escalation to User (Subagents AND Orchestrator)"
- Red Flags Table: +2 new entries (silent substitution, autonomous handling)
- Critical Rules: +2 new rules (#19 silent substitution, #20 escalation duty)


## [1.3.0] - 2026-05-03

### Added
- **Developer agent** — implementation specialist with coding standards: modular code, minimal diffs, no god files, preserve project style, don't break other logic, document risks
- **Full Pipeline v2** in using-subteams:
  - Step 3: Plan Defense (devils-advocate reviews plan before implementation)
  - Step 4: Backup tag before implementation
  - Step 6: Triple Review (code-reviewer + architecture-guard + devils-advocate in parallel)
  - Step 10: Mandatory risk & nuance documentation
  - Step 12: Cleanup (remove backup tag, worktree, move plan to completed)
- 6 new Critical Rules (#13-18): preserve style, no god files, minimal changes, don't break logic, document risks, backup tags
- Mandatory "Risks & Nuances" section in writing-plans skill

### Changed
- Agent count: 9 → 10
- Pipeline: reactive (implement → review) → proactive (plan → defend → backup → implement → triple review → test → verify → document → finish → cleanup)
- Devils-advocate: now used twice — once for plan defense, once for code challenge

## [1.2.0] - 2026-05-03

### Fixed
- **Critical:** Renamed marketplace from "claude-subteams" to "bn-skn" to avoid cache recursion bug (#34200) when marketplace name == plugin name
- install.sh: now creates marketplace wrapper and registers in known_marketplaces.json
- install.sh: jq dependency check with warning at install time
- install.sh: git dependency check (hard fail)
- uninstall.sh: cleans known_marketplaces.json
- All scripts: migration from old marketplace name (claude-subteams@claude-subteams → claude-subteams@bn-skn)

### Changed
- Plugin key changed: `claude-subteams@claude-subteams` → `claude-subteams@bn-skn`
- Version bumped to 1.2.0
## [1.1.0] - 2026-05-02

### Fixed
- All hooks: jq availability check with graceful exit if missing
- All hooks: printf instead of echo for variable output (handles -e/-n)
- pre-commit-gate: IFS= read -r for filenames with spaces/backslashes
- install.sh/uninstall.sh: HOME safety check (prevent rm -rf on empty HOME)
- install.sh: version read from plugin.json instead of hardcoded
- install.sh: CLAUDE.md snippet checks existence, skips duplicates
- INSTALL.md: version updated to 1.1.0
- **Critical:** uninstall.sh and update.sh used wrong plugin path — could not uninstall or update after install.sh
- **Critical:** uninstall.sh used wrong enabledPlugins key (`claude-subteams` instead of `claude-subteams@claude-subteams`)
- **Critical:** pre-commit-gate failed on systems using nvm — npx not in PATH for hook shell
- pre-commit-gate matched any command containing "git commit" string (false positives)
- pre-push-check matched branch names containing "main"/"master" as substrings
- pre-commit-gate warning said "staged files exceed 200 lines" when it checks total file size
- user-prompt-check triggered on generic words (fix, test, code) — high false positive rate
- uninstall.sh now also cleans installed_plugins.json (previously left stale entry)
- update.sh now migrates from old install path automatically

### Added
- Timeout on all synchronous hooks (prevents session hang if npx/tsc freezes)
- nvm sourcing in pre-commit-gate (graceful fallback if npx not found)
- CHANGELOG.md
- `claude --plugin-dir` dev workflow in README
- Environment requirements documented (nvm, jq)

### Changed
- Version bumped to 1.1.0
- plugin.json: added repository, license, homepage fields
- Dynamic skill count check in install.sh (no hardcoded number)
- Researcher agent: documented MCP dependency for WebSearch/WebFetch

## [1.0.0] - 2026-04-10

### Added
- Initial release: 9 agents, 46 skills, 6 hooks
- install.sh, uninstall.sh, update.sh scripts
- Templates: CONVENTIONS.md, ARCHITECTURE.md, BACKLOG.md, CHANGELOG.md, ADR template
- Hooks: pre-commit-gate, pre-push-check, post-edit-check, session-start, session-end-reminder, user-prompt-check

