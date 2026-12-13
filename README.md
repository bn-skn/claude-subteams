# claude-subteams

A Claude Code plugin that replaces ad-hoc prompting with a structured team methodology: one orchestrator Claude leads specialized sub-teams (code reviewer, test engineer, architecture guard, security auditor, and others), each dispatched with a precise brief, reviewed output, and integrated result — producing code that survives production.

## Philosophy

You are the **orchestrator**. You understand the work deeply, set direction, delegate parallelizable or specialized tasks to sub-team agents, verify every result yourself, and never hide behind subagents. Sub-teams are smart agents, not dumb executors — brief them with full context and they return structured, verifiable output.

## Quick Install

Inside Claude Code, run these two commands:

```
/plugin marketplace add bn-skn/claude-subteams
/plugin install claude-subteams@articortex
```

Or with the `claude` CLI:

```bash
claude plugin marketplace add bn-skn/claude-subteams
claude plugin install claude-subteams@articortex
```

A convenience shell wrapper is also available:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/bn-skn/claude-subteams/main/scripts/install.sh)
```

If the script doesn't work, see [INSTALL.md](INSTALL.md) for manual steps.

For install / update / uninstall / **repair** commands in one place, see [docs/CHEATSHEET.md](docs/CHEATSHEET.md) — including how to fix a broken `/plugins` or a legacy script-based install.

### Install via an AI agent

You can hand `llms-install.md` to any coding agent (Cursor, Windsurf, Claude Code itself, etc.) and it will run the pre-flight checks, execute the marketplace install, and verify the result — no manual steps required. Example invocation:

```
@llms-install.md install this plugin
```

The protocol walks the agent through dependency checks, marketplace add/install, reload instructions, and the post-reload smoke test. A companion `llms-uninstall.md` covers the reverse path.

### Development / Testing

To test the plugin locally without installing:

```bash
git clone https://github.com/bn-skn/claude-subteams /path/to/claude-subteams
claude --plugin-dir /path/to/claude-subteams
```

Use `/reload-plugins` inside Claude Code to hot-reload after changes.

### Releasing (maintainers)

A release bumps the version in **two** manifests, and both must move in the same commit:

- `.claude-plugin/plugin.json` — the version the plugin reports and installs as
- `.claude-plugin/marketplace.json` — the version the catalog advertises, which is what the CLI compares against to decide whether an update exists

Bumping only `plugin.json` is silent: the code ships fine, but `plugin update` can read a lower catalog version than the one already installed and conclude there is nothing to do. That happened for five releases straight (1.40.0 → 1.44.0) and left installs stranded on an old version.

Enable the guard once per clone:

```bash
git config core.hooksPath .githooks
```

`.githooks/pre-commit` then runs `scripts/check-version-sync.sh --staged` whenever either manifest is staged, and refuses the commit if the two versions disagree. It reads the **index**, not the working tree, so a locally-fixed file cannot mask a broken commit. Deliberate override: `git commit --no-verify`. The check also runs standalone against the working tree:

```bash
bash scripts/check-version-sync.sh
```

This is a repo-local git hook, not a plugin hook — it is not part of what `hooks/` ships to users.

### Requirements

- **git** — required for marketplace cloning
- **Node.js** (via nvm or global) — required for pre-commit-gate hook (tsc check) and, with npm, for the one-time agent-browser install
- **jq** — used by hooks to parse JSON input; mandatory in a project with a test contract (the commit gate denies without it)
- **Chrome** (system install) — for the live UI review; or run `subteams-browser setup` once
- **Claude Code ≥ 2.1.284** — the plugin's `bin/` commands (`subteams-tests`, `subteams-browser`) and SubagentStart/Stop with `agent_transcript_path`

See [Project suites & UI verification](#project-suites--ui-verification).

### Update

Two canonical steps — refresh the marketplace catalog, then update the installed plugin:

```bash
claude plugin marketplace update articortex        # 1. pull latest main from the repo into the catalog
claude plugin update claude-subteams@articortex    # 2. bump the installed plugin to that version
```

Then restart Claude Code (or `/reload-plugins`) to apply. `marketplace update` alone refreshes the source but does NOT change the installed (version-pinned) plugin — step 2 is what actually upgrades it.

Interactive equivalent inside Claude Code:

```
/plugin marketplace update articortex
/plugin update claude-subteams@articortex
/reload-plugins
```

Or with the shell wrapper (does both steps):

```bash
bash scripts/update.sh
```

### Uninstall

```bash
claude plugin uninstall claude-subteams@articortex
```

Or with the shell wrapper:

```bash
bash scripts/uninstall.sh
```

Uninstalling leaves the cache `${XDG_CACHE_HOME:-$HOME/.cache}/claude-subteams/` (agent-browser ~40 MB, test receipts, screenshots) and, if `subteams-browser setup` ran, Chrome for Testing in `~/.agent-browser/browsers` (~150 MB). Delete them by hand if you no longer need them.

### Upgrading from a pre-marketplace install (v1.7 and earlier)

If you installed via the old `install.sh` script, remove the stale local marketplace before reinstalling:

```bash
claude plugin marketplace remove bn-skn 2>/dev/null || true
rm -rf "$HOME/.claude/plugins/marketplaces/bn-skn"
```

Then follow the Quick Install steps above.

## Activation

After install, add this snippet to your project's `CLAUDE.md` (or global `~/.claude/CLAUDE.md`):

```markdown
## Development Methodology

For development tasks use the claude-subteams plugin (orchestrator + specialized sub-team agents).
Invoke skill "claude-subteams:using-subteams" before significant development work.
For small fixes — act directly, invoke code-review after if logic changed. Any logic change gets code-reviewer (and devils-advocate for non-trivial logic) — no "it's just one line" exemption.
Available agents: code-reviewer, test-engineer, architecture-guard, design-critic, prompt-evaluator, doc-agent, researcher, security-auditor, devils-advocate, developer, ui-tester, improvement-agent, gpt-code-reviewer, gpt-devils-advocate, prompt-engineer, agent-architect, agent-evaluator, gemini-analyst, gemini-code-reviewer, gemini-design-critic, gemini-frontend.
Building/editing agents, prompts, skills, or multi-agent systems → invoke agent-architect + prompt-engineer + prompt-evaluator (using-subteams Section 6.5). A product AI agent (tools, APIs, users) also gets the `agent-harness` skill for its runtime and `agent-evaluator` for its evals.
Test contract (optional): a `subteams:test-suites v1` block in this file names the project's test suites and UI/code files and turns the test checks into a commit gate — schema and how to generate it: skill `claude-subteams:claudemd-engineering` §9; process: `using-subteams` §6.7.
Project spec and roadmap (optional): `docs/SPEC.md` is the living spec (the product's requirements spec) by sector, and `docs/ROADMAP.md` the multi-level plan (milestone → sector → item checkboxes). Both carry `<!-- subteams:roadmap -->`, and the pipeline keeps them current as work lands (`living-plan` §7). Offered once per project; declined → the line `<!-- subteams:roadmap none -->` in this file.
```

This is an excerpt; the full current snippet is the file `templates/claudemd-snippet.md`.

**To deactivate:** remove the snippet from CLAUDE.md. No need to uninstall the plugin.

## Project suites & UI verification

Before a commit the model, following `using-subteams` §6.7, runs the project's own test suites and, for changes above the small-change threshold, two checks: **test-engineer** for logic and **ui-tester** for UI — the project's e2e suites plus a live look at the changed screens at 320 and 1280 px, with screenshots and a list of non-blocking improvements. The process is `using-subteams` §6.7; the design and its limits are [ADR-011](docs/adr/011-project-suites-and-ui-verification.md).

**Installs itself**

- `subteams-tests`, `subteams-browser` and `subteams-land` (multi-instance landing, 1.51.0) — on the Bash PATH from the plugin's `bin/`, for the main window and subagents alike.
- agent-browser 0.43.0 — on first use of `subteams-browser`, from the plugin's lock file (`npm ci --ignore-scripts`, sha512 checked) into `~/.cache/claude-subteams/agent-browser/0.43.0/` (~40 MB). Needs Node/npm. Never upgraded except by a plugin release; older cached versions are pruned. The first call runs a network `npm ci` even when agent-browser 0.43.0 is already on PATH (PATH is the fallback); a failed install is retried after 10 min or by `subteams-browser setup`.

**Per project**

- Test suites: whatever the project has. `subteams-tests` finds them (package scripts, Playwright/Cypress configs, pytest, Go, Cargo, Makefile targets), or reads them from the contract. It installs nothing.
- Playwright Test for the e2e layer: installed by you, or by `project-scaffold` when it creates a web project. In an existing project without it, ui-tester asks instead of installing.
- A browser: the system Chrome, or `subteams-browser setup` (downloads Chrome for Testing, ~150 MB, the only place the plugin downloads a browser). Without one the live review is reported as not done; the e2e layer still runs.
- The **test contract** — an optional block in `CLAUDE.md` (schema: `claudemd-engineering` §9). With it the commit gate **blocks** until the content the commit will record has green runs of the required suites and the required agent checks; without it the gate only **warns** the model and you. Draft one with `subteams-tests --init-contract`; decline with the `none` marker (the test gate then stays silent). Without a contract only the default test command (`npm test`, `pytest`, `go test`, `cargo test`) runs automatically; other discovered suites are only suggested.

**Commands**

```bash
subteams-tests                       # list suites, contract state (JSON)
subteams-tests --diff main           # + which changed files are UI / code / tests, what to run or skip
subteams-tests run --all-auto        # run every auto suite and record receipts (or: run <suite>)
subteams-tests status                # what the gate will require for the staged content (nothing staged: the working tree)
subteams-tests --init-contract       # print a contract draft
subteams-browser --session <name> screenshot /abs/path.png   # agent-browser with a mandatory own session
```

Exit codes of `subteams-tests`: 0 ok · 1 error / something missing (`status`) · 2 broken JSON in the contract or `package.json` · 3 no `jq` · 64 bad usage; `run` exits with the suite's own code. `subteams-browser` passes an allowlist of agent-browser commands and of options in any position, with `--session <name>` before the command; `--` ends option checks, so text that starts with a dash goes after it (`fill '#f' -- --text`). Everything else exits 2 — e.g. `state save` / `state load`, `install`, `upgrade`, `close --all`, `session id`, `open --headers`, and options that reach the real profile, files or browser binary (`--profile`, `--args`, `--state`, `--executable-path`). It runs agent-browser with a neutral empty config (your `~/.agent-browser/config.json` and a project's `agent-browser.json` are not loaded) and without `AGENT_BROWSER_*` variables except `AGENT_BROWSER_EXECUTABLE_PATH`. 127: agent-browser or Chrome unavailable. The first call may install agent-browser (`npm ci` up to 90 s, plus a wait if another install is running).

**Committing under a contract** — the gate checks a commit line only in the allowed shape `[cd /abs &&] [git add <literal paths> &&] git commit [-a] [-m '…' | -F - <<'EOF'] [-- <paths>]`, followed only by read-only actions, commands joined by `;`, `&&` or a newline; for it the tree the gate checks is the tree git will record. Any other shape (a pipe into the commit, `||`, `&`, subshells, `$(…)` outside single quotes, `bash -c`, config or index overrides, …) is denied with a hint; without a contract the gate only warns. `subteams-tests status` reads the index, so with `-a`, `<paths>` or `--amend` it can differ from what the gate checks. In a shared working tree, a tracked file with unstaged edits outside the commit denies it unless another live instance has claimed it (`multi-instance`).

**Switches** — `CLAUDE_SUBTEAMS_SKIP_TEST_GATE`, `CLAUDE_SUBTEAMS_NO_AUTO_INSTALL`, `CLAUDE_SUBTEAMS_AGENT_BROWSER`: see [Environment variables](#environment-variables).

**Cost** — measured on the 1.50 acceptance (Nov 2026, Opus headless, 19 sessions, about $12.6 in total). The figures are whole sessions (implement, review, checks, commit), not the marginal cost of one check: without ui-tester / test-engineer $0.15–0.56 and 18–140 s on the fixture app; with one or both $0.47–1.26 and 2–5.5 min; a greenfield app (E9) and a webchat change in a real project (E8: unit + e2e + ui-tester) about $1.95 and 8–14 min each.
What raises the cost is dispatching ui-tester / test-engineer and the size of the task; each gate deny (1–3 per commit in acceptance, 2 on average) adds a turn. Tokens per check were not measured separately.

### New project: UI testing in three steps

1. **Create the project through the plugin** (`project-scaffold`, then the pipeline). For a web app it installs Playwright Test as part of the project, with `webServer` and a literal `baseURL` in `playwright.config`, and a first e2e test.
2. **Add the contract** once the app and its tests exist: `subteams-tests --init-contract`, review the draft (narrow `ui_globs`, mark anything needing keys or network `opt-in`/`live`), paste it into `CLAUDE.md`, and commit it **alone**. `project-scaffold` does this as its Step 5; in an autonomous run it commits the draft and says so.
3. **Work as usual and say "commit".** The model, following `using-subteams` §6.7, runs the suites and dispatches ui-tester / test-engineer when the change needs them; under the contract the gate lets the commit through only when nothing is missing (`subteams-tests status` shows it beforehand). The final answer lists suite results, skipped suites, screenshot paths and ui-tester's improvements.

For an existing project: the plugin offers the contract once, when it finds an e2e suite or UI files.

## Skills

All 57 skills (auto-loaded on demand by description match; `using-subteams` loads at session start):

| Sub-team | Skill | Description |
|---|---|---|
| core | `using-subteams` | Orchestrator meta-skill — methodology, pipeline, red flags. Loaded at session start. |
| core | `model-selection` | Guide for choosing sonnet vs opus per task type. |
| core | `context-gaps` | Noticing that context is missing and fetching from the right source: gap classification (shared past / code / outside world), calibration, "similar-by-words is not one fact", "empty result is not proof of absence". |
| core | `delivering-to-user` | The recipient pass before an expensive delivery — document, render, diff, subagent output. Includes the raw-output exception and progress signalling. Message SHAPE is deliberately not here: see CHANGELOG 1.44.0. |
| core | `context-management` | Managing the context window, checkpoints, and session summaries. |
| core | `lazy-implementation` | Vendored ponytail core (MIT): the 7-rung YAGNI ladder — the laziest solution that actually works; security/trust-boundary never trimmed. Also embedded in the developer agent. |
| core | `autonomous-loop` | Home of Autonomy Mode (bounded autonomous execution, gated by the `autonomy-gate` hook on a fresh contract record; contains drift, not a sandbox — ADR-007) and the in-session plan loop, strictly opt-in: explicit operator request + fresh autonomy run record. Item → pipeline (review floor holds, fixes until clean) → mechanical checkpoint → next; when the plan closes, full suites and a review of the whole run diff; any operator message is the kill-switch. |
| agents | `agent-engineering` | Design multi-agent systems: orchestrator + specialists, context engineering, token efficiency, standardized contracts. |
| agents | `subagent-prompt-design` | Design subagent prompts: minimal context, restricted tools, standardized output, explicit handoff. |
| agents | `agent-harness` | Harness engineering for a product AI agent: tools layer (validation, retries, structured errors, idempotency), trust model for untrusted content, boundaries and human approval, state, loops, critic, observability. |
| agents | `agent-evals` | Evaluating a product AI agent end to end: error analysis, golden set, code checks incl. expected/forbidden tool calls, calibrated LLM judge, fault injection and error recovery rate, pass^k, regression gate, online evaluation. Dispatches agent-evaluator. |
| planning | `brainstorming` | Explores intent and requirements before any implementation. For greenfield/structural work, captures decisions as ADRs and projects them into `ARCHITECTURE.md`/`CONVENTIONS.md` (gated by `check-arch-docs.sh`). |
| planning | `writing-plans` | Turn a spec into a step-by-step implementation plan before touching code. |
| planning | `living-plan` | The single plan-of-record every actor reads/writes, in two weights — a light contract (scope / acceptance criteria / non-goals) for risk-triggered or multi-session work, or a full package → criterion → status matrix for multi-package/contracted work. Write-once acceptance criteria; validated by `check-plan.sh`. Also the project level: a living `docs/SPEC.md` (what the product does, by sector) and a multi-level `docs/ROADMAP.md`, offered once per project. |
| execution | `parallel-dispatch` | Run 2+ independent tasks concurrently without shared state or sequential dependencies. |
| execution | `finishing-branch` | Decide how to integrate completed work — merge, PR, or cleanup. |
| execution | `receiving-review` | Verify and triage review feedback with technical rigor before implementing it. |
| execution | `systematic-debugging` | Reproduce → root-cause → fix → verify, before proposing any fix. |
| execution | `self-optimization` | Iterative improve-test-deploy cycle for prompts, skills, and CLAUDE.md. |
| docs | `decision-context` | Mandatory Decision / Why / Alternatives / Risks / Linked block for every non-trivial change. Companion to `adr-tracker`. |
| docs | `adr-tracker` | Numbered lightweight-MADR ADRs in `docs/adr/` for project-wide decision history. |
| docs | `doc-quality-gate` | Classifies a change (cosmetic/feature/architectural/breaking) and defines the docs each class needs. |
| docs | `claudemd-engineering` | Standards for writing and maintaining concise, prioritized, regularly-pruned CLAUDE.md files. Home of the test contract schema (§9). |
| docs | `skill-engineering` | Standards for high-quality SKILL.md: one job per skill, numbered checklists, critical rules, mandatory testing. |
| architecture | `clean-architecture` | Enforces layered architecture, dependency direction, and file-size limits (requires CONVENTIONS.md). |
| architecture | `conventions-enforcer` | Validates project structure, file sizes, import direction, and naming against CONVENTIONS.md. |
| architecture | `service-boundaries` | Decision framework for service decomposition: split vs keep together, bounded contexts, data ownership. |
| architecture | `refactoring` | Safe refactoring: identifies god-files, circular deps, DRY violations; small steps with tests. |
| scaffolding | `project-scaffold` | Bootstrap a project doc/config skeleton — OR retrofit missing docs into an existing project (non-destructive). |
| scaffolding | `scaffolding` | Create new services, modules, API endpoints, skills, or agents from templates. |
| design | `design-to-code` | Pipeline from text spec to working code with design system, browser preview, and feedback loop. |
| design | `design-qa` | Compare implementation against spec: heuristic evaluation, visual consistency, responsiveness. |
| design | `accessibility` | WCAG 2.1 AA audit: semantic HTML, keyboard nav, screen readers, color contrast, ARIA. |
| quality | `code-review` | Structured review checklist: security, correctness, performance, SOLID — and how to brief the reviewer. |
| quality | `adversarial-testing` | Tests designed to break the code: edge cases, invalid data, race conditions, boundary violations. |
| quality | `test-driven-development` | Red-Green-Refactor: write the test first, watch it fail, write minimal code to pass. |
| quality | `ui-testing` | Reference for UI checks: project e2e via `subteams-tests`, live review via `subteams-browser`; new e2e tests only in the project's existing framework. |
| quality | `codebase-improvement` | Proactive codebase analysis; dispatches improvement-agent for health checks and tech-debt discovery. |
| quality | `lint-and-style` | Consistent code style via linters, formatters, and editor config (ESLint, Prettier, EditorConfig). |
| quality | `prompt-evaluation` | Test prompts and skills against regression cases with pass/fail metrics. |
| security | `security-audit` | OWASP Top 10, prompt-injection, input validation, auth/authz; dispatches security-auditor. |
| security | `config-and-secrets` | Env config, secrets protection, .gitignore enforcement, rotation, protected-file integrity. |
| security | `dependency-audit` | Vulnerabilities, lockfile integrity, license compliance, unused packages, update strategy. |
| backend | `api-design` | REST design: resource naming, HTTP methods, status codes, versioning, Zod validation, OpenAPI. |
| backend | `database-design` | Schema design, migrations, query optimization; SQLite WAL mode and FTS5. |
| backend | `data-engineering` | Data pipelines, ETL processes, data validation, and data-quality systems. |
| backend | `error-handling` | Retry/backoff, circuit breakers, graceful degradation, structured errors; fix root causes. |
| ops | `ci-cd-pipeline` | Set up and modify CI/CD pipelines, deployment workflows, environment promotion. |
| ops | `git-workflow` | Branching strategy, conventional commits, and PR workflow. |
| ops | `using-git-worktrees` | Isolated git worktrees for feature work or plan execution: directory conventions incl. native `.claude/worktrees/`, `.worktreeinclude` for secrets, shared `node_modules` via `scripts/worktree-setup.sh` (never `npm install` from a worktree), what a worktree does NOT isolate, and teardown of locked worktrees. |
| ops | `monitoring-logging` | Structured logging, health checks, alerting, and observability for services. |
| ops | `incident-management` | Production incident response, root-cause analysis, and postmortems. |
| ops | `mobile-development` | Building, architecting, and deploying React Native, Flutter, or native apps. |
| ops | `i18n-localization` | Internationalization, translation workflows, and locale-specific formatting. |
| research | `live-research` | Fetch current library/API docs before coding against fast-moving SDKs (`/research`, `/whatsnew`). |
| cross-model | `cross-review` | GPT (Codex) + Claude critics in parallel, plus the Gemini lane when agy is available, to break model-monoculture blind spots (`/cross-review`, `/rescue`); a missing lane is skipped and named — Claude-only when both Codex and agy are down. |
| coordination | `multi-instance` | Opt-in coordination for several Claude Code instances on one repo. `=1` = worktree mode (1.51.0): one worktree per instance (`claude -w`), no claims, branches land on `main` with **`subteams-land`** (suites on the exact tree under `gate-lock`, fast-forward under `commit-lock`); `=claims` = shared tree, claim before edit. `commit-lock`, `gate-lock`, mailbox + auto-notify, soft cap of 5. Portable (file-based, not agent-teams). |

## Agents

The `SubagentStart` hook injects the honesty invariant into every subagent — claim provenance (TRUSTED / ATTRIBUTED / UNVERIFIED), anti-hedge, tool-failure honesty, and a materiality threshold for when research is required; each agent also carries a one-line reminder for hosts where the hook does not run. Authoritative detail lives in `using-subteams` §4.1.

| Agent | Model | Role |
|---|---|---|
| `code-reviewer` | opus | Senior code review: security, correctness, performance, SOLID. Read-only access. |
| `test-engineer` | opus | Adversarial unit and integration tests; runs new and existing suites via `subteams-tests`. Full file access. |
| `architecture-guard` | opus | Structural and dependency drift checks. Read-only access. |
| `design-critic` | opus | UI implementation vs. design spec compliance. Read-only access. |
| `prompt-evaluator` | opus | Prompt and skill regression testing (one prompt or skill; a whole agent goes to `agent-evaluator`). Read + write. |
| `doc-agent` | sonnet | Documentation freshness checks and updates. Write access, no Bash. |
| `researcher` | opus | Deep technology research. Read + web (WebSearch, WebFetch). |
| `security-auditor` | opus | Security-sensitive changes, secrets, and auth flows. Read-only access. |
| `devils-advocate` | opus | Challenges assumptions: "what if?", edge cases, scale, necessity. Full pipeline; on Standard only for non-trivial logic (code-reviewer covers every logic change). |
| `developer` | sonnet | Implementation specialist: modular code, minimal diffs, style preservation. |
| `ui-tester` | sonnet | Runs the project's e2e suites via `subteams-tests`, reviews changed screens live at 320/1280 px via `subteams-browser` with mandatory screenshots, lists improvements. Monkey mode on request. |
| `improvement-agent` | opus | Proactive codebase analyst. Finds improvement opportunities, returns prioritized proposals (read-only). |
| `gpt-code-reviewer` | sonnet (+Codex/GPT) | Cross-model code review via `codex exec`. Finds bug classes Claude-family models under-weight. Read-only; graceful-skips if Codex unavailable. |
| `gpt-devils-advocate` | sonnet (+Codex/GPT) | Cross-model architectural challenge via `codex exec`. Different training distribution than Claude. Read-only; graceful-skip. |
| `prompt-engineer` | opus | Authors and optimizes prompts, system prompts, and tool/skill instructions. Context-first, eval-driven. Read + write. |
| `agent-architect` | opus | Designs subagents and multi-agent systems: boundaries, orchestration, tool scoping, contracts. For a product AI agent also its harness (`agent-harness`). Read + write. |
| `agent-evaluator` | opus | Designs and runs evaluation for a whole product AI agent: golden set, code checks, calibrated judges, fault injection, regression gate, online evaluation (`agent-evals`). Read + write + Bash. |
| `gemini-analyst` | sonnet (+Antigravity/Gemini) | Multimodal media analysis via `agy` CLI: video frames with temporal precision, images; Gemini second opinion. Read-only repo; graceful-skips if agy unavailable. |
| `gemini-code-reviewer` | sonnet (+Antigravity/Gemini) | Third cross-review lane via `agy` (strongest available Gemini, auto-detected) — runs alongside the GPT critics in a cross-review (Full pipeline, cross-review triggers, explicit request) when agy is available. Read-only; graceful-skip with mandatory degradation notice. |
| `gemini-design-critic` | sonnet (+Antigravity/Gemini) | Optional cross-model design lane via `agy`: structured critique of rendered visuals (screenshots, renders). Opt-in per design-qa §6.5. Read-only; graceful-skip with mandatory degradation notice. |
| `gemini-frontend` | sonnet (+Antigravity/Gemini) | Competing frontend draft from a brief via `agy` (strongest available Gemini, auto-detected): unedited self-contained HTML alternative to the Claude pipeline. Direct-call first via `scripts/gemini/frontend.sh`. |

## Hooks

| Event | Hook | Purpose |
|---|---|---|
| `SessionStart` | `session-start` | Checks for stale BACKLOG items and active plans from previous sessions. Since 1.50 it also injects, once per repository, an offer to add a test contract when the repo has UI files or an e2e suite and neither a contract nor the `none` marker; and, at every start without `jq`, warns the user that the gates are off and repos with a contract block commits. Methodology activation stays in CLAUDE.md. |
| `PreToolUse` (Bash) | `pre-commit-gate` | Before a `git commit`: runs tsc / mypy / go build and requires a finished code-reviewer run in the session when the commit includes code. Counts what the command itself will commit (`git add … && git commit`, `-a`, pathspec), parsed by `hooks/lib-gitcmd.sh`; the block reason goes to stderr so the model sees it. Size signal past 400 lines. Test gate: under a test contract accepts only the allowed commit-line shape, computes the tree the commit will record (`hooks/lib-commitscan.sh`, a statement-level view of the line, plus `scripts/lib-testclass.sh`) and compares it with recorded suite runs and ui-tester / test-engineer checks — blocks under a test contract, warns without one, silent under the `none` marker (see [Project suites & UI verification](#project-suites--ui-verification)). |
| `PreToolUse` (Bash) | `pre-push-check` | Advisory (`additionalContext`) on a push to main/master or a force push; never blocks. |
| `PreToolUse` (Edit/Write/MultiEdit/NotebookEdit/Bash) | `autonomy-gate` | Enforces scoped autonomy grants — blocks out-of-scope or cap-exceeding writes and edits to the grant's own run record before they land. Inert unless `CLAUDE_SUBTEAMS_AUTONOMY` is set. Delegates scope/cap checks to `scripts/autonomy-check.sh`. Contains agent drift off scope; not a sandbox against a shell-equipped agent — see [ADR-007](docs/adr/007-autonomy-enforcement-architecture.md). |
| `PreToolUse` (Edit/Write/MultiEdit) | `convention-preflight` | Inert unless `CLAUDE_SUBTEAMS_AUTONOMY` is set. In an autonomous run, denies growing a code file past 400 lines (an edit adding more than 40 net lines to a file already over 400, or a single write over 400 lines that creates or grows a file). Override: `CLAUDE_SUBTEAMS_SKIP_PREFLIGHT=1`. |
| `SubagentStart` / `SubagentStop` | `subagent-rails` | Start: injects a static rails pointer + honesty reminder into every spawned subagent (plugin text only, never repo content). Stop: writes the review marker `pre-commit-gate` checks, when a code-reviewer subagent finishes; for ui-tester / test-engineer, a receipt with the agent's status and the content it checked — in every repository where the agent left suite or screenshot receipts (another repository than the session's only if the agent's transcript names its absolute root); a final answer without a parsable first-line `Status:` leaves a `rejected` receipt the gate names. 20 s timeout. |
| `PostToolUse` (Edit/Write) | `post-edit-check` | Async check after file edits; warnings delivered as `additionalContext`. |
| `Stop` | `session-end-reminder` | **Advisory** documentation reminder, fired **at most once per undocumented changeset** (marker keyed on `session_id` stores the reminded file set; re-fires only for new undocumented files after a cooldown, default 45 min via `CLAUDE_SUBTEAMS_DOC_REMIND_COOLDOWN_MIN`). Detects this session's code changes — uncommitted, or committed since its first edit, in any repo or worktree it edited — without `*.md` updates in the same repo, and delivers a hybrid, never-blocking notice: a framed advisory to the model via `additionalContext` ("not a task — surface to the user") + one `systemMessage` line to the operator. Escalates the advisory wording on breaking signals (file deletions, schema/migration files) — see the `doc-quality-gate` skill. Escape hatch: `CLAUDE_SUBTEAMS_SKIP_DOC_CHECK=1`. See [ADR-009](docs/adr/009-session-end-hybrid-advisory.md) and "Configuration" below. |
| `UserPromptSubmit` | `user-prompt-check` | Scope hint (development / agentic work) as `additionalContext`. |

When `CLAUDE_SUBTEAMS_MULTI_INSTANCE=1` (see the `multi-instance` skill), additional **opt-in** hooks run — zero effect when unset: `session-start` also registers the instance + injects the roster; `user-prompt-check` / `post-edit-check` also refresh the liveness heartbeat; `coord-notify` (on `UserPromptSubmit` **and** `PostToolUse`) injects a count of unread peer mailbox messages; `coord-session-end` (on `SessionEnd`) deregisters the instance and releases its claims. In worktree mode `worktree-guard` (`PreToolUse` on `Edit|Write|MultiEdit|NotebookEdit`) is the one blocking multi-instance hook: with ≥2 live instances, editing a file in the MAIN checkout is warned once, then denied (exempt: `CLAUDE_SUBTEAMS_MAIN_OWNER=1`, git-ignored paths, `.git/`; fails open; does not catch Bash writes).

## Configuration

### Environment variables

| Variable | Purpose | Default |
|---|---|---|
| `CLAUDE_SUBTEAMS_SKIP_DOC_CHECK` | Set to `1` to silence the Stop hook's documentation advisory entirely. Use for scratch / experimental work where doc updates are deliberately deferred, or in CI / batch contexts where the cycle does not apply. | unset (advisory active) |
| `CLAUDE_SUBTEAMS_DOC_REMIND_COOLDOWN_MIN` | Minimum age (minutes, positive integer) of the doc-advisory marker before new undocumented files may trigger a re-fire within the same session. Invalid values fall back to the default. | 45 |
| `CLAUDE_SUBTEAMS_MULTI_INSTANCE` | `1` = worktree mode in a git repo (own worktree per instance, no claims, `subteams-land`; falls back to claims if worktrees are impossible); `claims` = the pre-1.51 shared-tree mode (claims mandatory) — **`=1` meant claims before 1.51.0**. Unset / `0` / `off` means the whole subsystem is a no-op — `coord.sh` exits 0 without output and the opt-in hooks do nothing. | unset (off) |
| `CLAUDE_SUBTEAMS_MAIN_OWNER` | Set to `1` in the environment of a service that lives in the main checkout (e.g. a bot): `worktree-guard` then never denies its edits there. Default unset. | unset |
| `CLAUDE_SUBTEAMS_MAX_INSTANCES` | Soft cap on simultaneously live instances. Exceeding it **never blocks registration** — an already-running session cannot be un-started, and an unregistered instance would hold no claims and sit off the roster, which is the exact failure the substrate exists to prevent. It registers, warns loudly, and returns **exit 6; callers MUST treat 6 as success** (only exit 8 means registration itself failed). Non-numeric values warn and fall back to the default. | 5 |
| `CLAUDE_SUBTEAMS_HEARTBEAT_TTL` | Liveness fallback (seconds) for harnesses where the real `claude` pid cannot be resolved. With a trusted pid, liveness is authoritative via `kill -0` and this is unused. | 1800 |
| `CLAUDE_SUBTEAMS_SKIP_TEST_GATE` | Set to `1` to let the commit gate pass without suite runs and agent checks in a project with a test contract. Yours to set: the hook reads the environment Claude Code was started from, so the model cannot set it inline in a command. | unset (gate active) |
| `CLAUDE_SUBTEAMS_NO_AUTO_INSTALL` | Set to `1` to stop `subteams-browser` from installing agent-browser itself. Without an installed 0.43.0 the live UI review is then reported as not done. | unset (auto-install on first use) |
| `CLAUDE_SUBTEAMS_AGENT_BROWSER` | Path to an agent-browser executable to use instead of the plugin's cached copy. Used as is, without the version check. | unset |
| `CLAUDE_SUBTEAMS_COORD_HOME` | Where the coordination ledgers live (instances, claims, inboxes, locks), keyed per repo. Override to isolate tests from a live registry. | `~/.claude/subteams` |

### Doc-advisory details

The `session-end-reminder` hook surfaces the doc cycle described in the `decision-context` skill as a **never-blocking advisory, at most once per undocumented changeset** (the marker keyed on the Stop payload's `session_id` stores the file set already reminded about; a re-fire needs both a new undocumented file and an elapsed cooldown — default 45 min, `CLAUDE_SUBTEAMS_DOC_REMIND_COOLDOWN_MIN`; no usable `session_id` → falls back to firing per turn). Delivery is hybrid: the model receives a framed advisory via `hookSpecificOutput.additionalContext` (opens with "Advisory (not a task — surface to the user, don't act now)", ends on a passivity anchor), and the operator sees one fixed `systemMessage` line. Classification:

What counts as changed (since 1.55.1): the session repo's uncommitted files, plus every file the session wrote with Edit/Write in any repo or linked worktree that is still dirty or was committed on a local branch since its first edit and since the last reminder (the per-session registry `session-files/<session_id>` written by `post-edit-check`). Committing within the turn, working in another repo, or landing and removing a worktree no longer hides the change. Docs count per repo: a `.md` in one repo does not document code in another; a repo that keeps no `.md` at all is not nagged.

- **No changes** → silent pass (does not consume the once-per-changeset slot).
- **Only `*.md` files changed** → silent pass (docs are what changed).
- **Code + docs both changed** → silent (since 1.55.1), unless breaking signals are present and CHANGELOG.md was not updated; the documented changes then leave the window, so they do not cover code written later in a long session.
- **Code changed without `*.md` updates in its repo** → advisory listing those files (at most 30, then "… and N more"); escalated wording on breaking signals (deletions, schema/migration files).
- **Not in a git repo** → soft advisory only, no change detection.
- **`CLAUDE_SUBTEAMS_SKIP_DOC_CHECK=1`** → fully silent.

Neutral files that never trigger the advisory: `.gitignore`, `.gitattributes`, `.editorconfig`, lock files (`package-lock.json`, `yarn.lock`, `pnpm-lock.yaml`, `Cargo.lock`, `go.sum`, `poetry.lock`, `uv.lock`, `composer.lock`), `.DS_Store`.

## Templates

Project scaffolding templates in `templates/`:

| File | Purpose |
|---|---|
| `CONVENTIONS.md` | Coding conventions: structure, naming, limits, error handling. |
| `ARCHITECTURE.md` | Architecture documentation: diagram, layers, data flow, ADR links. |
| `BACKLOG.md` | Task tracking: in progress, next up, ideas, done. |
| `CHANGELOG.md` | Keep-a-Changelog format for release notes. |
| `adr-template.md` | Lightweight MADR for architectural decisions. |

Bootstrap templates for new projects in `templates/project-init/` (used by the `project-scaffold` skill):

| File | Purpose |
|---|---|
| `SYSTEM.md` | Two-layer template: system description + append-only decisions journal (decision-context format). |
| `CLAUDE.md` | Full project instructions template wired into this plugin's methodology. |
| `README.md` | Minimal project README with stack/setup/usage placeholders. |
| `dot-gitignore` | Stack-agnostic .gitignore (renamed to `.gitignore` at scaffold time). |

## vs. superpowers

| | claude-subteams | superpowers |
|---|---|---|
| Focus | Team methodology + full SDLC pipeline | Broad collection of individual skills |
| Orchestration | First-class: briefing protocol, file conflict prevention | Per-skill dispatch |
| Hooks | Pre-commit gate, session start/end, post-edit | Varies |
| Agent roster | Built-in named agents with defined roles | Ad-hoc |
| Compatibility | Use one or the other — not both | Use one or the other — not both |

## License

MIT
