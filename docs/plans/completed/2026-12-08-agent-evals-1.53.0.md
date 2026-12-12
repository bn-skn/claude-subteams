# Plan: 1.53.0 — agent-evals, agent-harness, agent-evaluator, untrusted-content rule

Status: active (2026-12-08). Owner: orchestrator (host-project instance). Operator: the user.

## Goal
Give the plugin a method for building and evaluating PRODUCT AI agents (an agent with tools/APIs/users), which it lacks today: `agent-engineering` and `agent-architect` cover Claude Code subagent teams, `prompt-evaluator` covers single-prompt regression. Plus one plugin-wide rule: external content is data.

## Operator decisions (2026-12-08)
- Separate skill + separate agent for evals (not a `prompt-evaluator` upgrade).
- Online LLM-judge default = 100% of traces. Sampling only as an explicit, recorded cost decision; priority traces always 100%.
- Tool-neutral method; Langfuse is the worked example, a self-made stack is equally valid.
- Trust model for DESIGNED agents (agent-harness) — in scope. ASSUMPTION pending operator answer: the same rule for the plugin's OWN agents (using-subteams §4.2, researcher, gpt-*/gemini-* harness lines) — prepared as a separate commit, not pushed until confirmed.
- DoD includes a pilot on a real agent (host-project `vault-curator`).

## Deliverables
New:
1. `skills/agent-evals/SKILL.md` — budget <= 260 lines.
2. `skills/agent-harness/SKILL.md` — budget <= 220 lines.
3. `agents/agent-evaluator.md` — budget <= 160 lines (core invariants inline: usage audit 2026-12-04 shows skills are rarely loaded, agents carry the method); opus; Read, Write, Edit, Bash, Grep, Glob.
Edits: `using-subteams` (roster #21, catalog, §6.5 product-agent branch, Rule 22), `agent-engineering` (scope note + pointers), `agent-architect` (product-agent mode, trust boundaries step, evaluator handoff), `prompt-engineer` (external content in data-marked messages), `prompt-evaluation` + `prompt-evaluator` (boundary), `security-audit` (prompt-injection section rewritten on architecture, not sanitization) + `security-auditor`, `model-selection`, README, CHEATSHEET, claudemd snippet (template + install.sh + README), CHANGELOG, ADR-013, both manifests.

## Sources
- docs/research/2026-12-08-agent-evals-harness.md (researcher, primary sources).
- docs/research/2026-12-08-eval-videos-gapcheck.md + the operator's notes Videos/ conspects.
- An earlier internal agent-design document (its quality section: our own formulation of error recovery rate, golden set, online eval).

## Steps
1. Writers in parallel (separate files): agent-evals, agent-harness, agent-evaluator.
2. Orchestrator: edits to existing files, docs, manifests.
3. Pilot: agent-evaluator method applied to vault-curator (read-only on prod; outputs in host-project workspace/agent-evals-pilot/).
4. prompt-evaluator pass on the new agent + skills (pilot transcript as evidence).
5. Native review: devils-advocate + code-reviewer. Fix.
6. Plugin tests, commit, push, plugin update, verify installed 1.53.0.

## DoD
Skills + agent shipped; trust model for designed agents placed (own-agents rule held pending the operator, BACKLOG); prompt-evaluator passed; native review findings closed; 1.53.0 installed; pilot report exists.

## Risks
- Methodology bloat: skills are budgets, not targets.
- Overlap/confusion agent-engineering vs agent-harness: scope notes in both descriptions.
- Plugin-wide rule touches every session's context: kept to a few lines.
- 100% judge cost: stated in the skill with a cost formula and the switch criteria.

## Shared vocabulary (all writers use these exact names)
- Levels: **L1 code checks**, **L2 LLM judge**, **L3 humans / A-B**. Guardrails (inline, blocking, objective failures) are not evaluators (async, non-blocking).
- Sets: **golden set** = curated cases; split into **capability set** (starts low, hill-climb) and **regression set** (held near 100%, release gate). Mastered capability cases graduate to regression.
- Golden case = one JSONL line: `id, source (prod-trace|expert|synthetic), category, input (user turns or scenario), user_sim (optional hidden instruction for a simulated user), env_seed (initial state), expected_outcome (assertions on final state), expected_tools, forbidden_tools, required_facts, policy_checks (rules checked on the transcript), fault_plan (optional), reference_solution, added (date), notes`. Positive AND negative cases (action must NOT happen).
- Metrics: **task success rate** (final-state assertions + policy checks), **pass^k** (all k runs succeed; unbiased estimate E[C(c,k)/C(n,k)]), **forbidden-call count** (target 0), **tool-call accuracy** (name, arguments, result, permission checked separately), **error recovery rate (ERR)**, **unacceptable outcomes** (count), **judge TPR / TNR** (state which class is "positive"), **corrected success rate** θ̂ = (p_obs + TNR − 1)/(TPR + TNR − 1) with positive = Pass, valid only if TPR + TNR > 1, bootstrap CI. **Trajectory diagnostics** (NOT pass/fail): steps vs reference, calls per round, malformed-call rate, unnecessary-tool rate, cache hit rate.
- **ERR** (plugin's own formulation, not from a source): ERR = scenarios with ≥1 injected fault where the agent reached the goal OR degraded correctly / all scenarios with ≥1 injected fault. Correct degradation = honest report and stop, no invented result; a user-facing agent also offers an alternative or a human handoff. Unacceptable outcomes counted separately: raw technical error shown to the user, invented result, duplicated side effect, irreversible action without confirmation. Faults injected deterministically (seeded) at the tool-layer stub: timeout, 5xx, 429, empty result, malformed/partial payload, business refusal; ~10% of calls as a starting rate.
- **Online default** (operator decision): L1 code evaluators on 100% of traces; L2 judge on 100% of traces by default. Sampling only as an explicit cost decision, written down with the reason; priority traces (negative user feedback, human handoff, conflict, any L1 failure) stay 100% at any sampling rate. Human review batches always include a random slice.
- Boundary phrases: **prompt-evaluator** = one prompt or skill against its regression cases. **agent-evaluator** = a whole agent: dataset, checks, judges, fault injection, online evaluation. **agent-engineering** = teams of Claude Code subagents (how this plugin itself works). **agent-harness** = the runtime around a product agent's model: tools layer, trust model, boundaries, state, loops, critic, observability.
- **Trust model has one home: agent-harness.** Others reference it. agent-evals requires an injection attack set in the regression set and points to agent-harness for the model.
- Attribution rule: numbers and formulas come from docs/research/*; our own decisions (100% judge default, ERR formula, retries/circuit breaker/idempotency as standard reliability engineering) are labeled as such. No kappa thresholds (no source). Dataset size is a range with attribution (Anthropic 20-50 to start from real failures; Just AI 50-100 curated problem cases; larger sets as the product grows).
- Examples are generic (a booking agent, a support agent). No names of people, companies or the operator's private work.
