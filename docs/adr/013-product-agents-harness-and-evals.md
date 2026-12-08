# ADR-013: Product agents get their own skills — agent-harness (runtime + trust model) and agent-evals (with agent-evaluator)

**Status:** accepted
**Date:** 2026-12-08

## Context

The plugin covered teams of Claude Code subagents (`agent-engineering`, `agent-architect`) and single-prompt regression (`prompt-evaluation`, `prompt-evaluator`). It had nothing for a PRODUCT AI agent — a model with tools, external APIs and users: no tools-layer rules (retries, idempotency, structured errors), no trust model for tool results and retrieved content, no method for golden sets, calibrated judges, fault injection or online evaluation. Untrusted-content rules existed only for web docs (`brainstorming`, `live-research`) and documents (`doc-agent`); `security-audit` relied on input sanitization against prompt injection.

Owner decisions of 2026-12-08: a separate skill and a separate agent for evals (not an upgrade of `prompt-evaluator`); the online LLM judge runs on 100% of traces by default, sampling only as a recorded cost decision; the method is tool-neutral, Langfuse is a worked example only; a pilot on a real agent is part of done.

A usage audit (host-project, 2026-12-04) found that skills are rarely loaded through the Skill tool and agents carry the method. Rules that only live in a skill body fire unreliably.

## Decision

- **`agent-harness`** — runtime of a product agent: context, tools layer, trust model, boundaries, state, loops, critic, observability. It is the single home of the trust model for designed agents (Rule of Two, architectural injection patterns, sanitization as defense in depth only, authorization in code).
- **`agent-evals`** + agent **`agent-evaluator`** (opus; DESIGN / RUN / AUDIT modes) — error analysis first, golden set (capability + regression files, positive and negative cases), L1 code checks on final state and tool calls, L2 judges calibrated by TPR/TNR, seeded fault injection with error recovery rate (ERR, the plugin's own formula), pass^k, injection attack set, regression gate, online evaluation.
- Load-bearing invariants are inlined in `agent-evaluator` and in `agent-architect`'s new product-agent mode, which read the skills by absolute path.
- `agent-engineering` is scoped to Claude Code subagent teams; `prompt-evaluation` to one prompt or skill; `security-audit`'s prompt-injection checklist is rewritten on architecture.
- Provenance is labeled inside the skills: research sources vs the plugin's own decisions vs standard reliability engineering.

## Alternatives considered

- **Upgrade `prompt-evaluator` to whole-agent evaluation** — its contract (one prompt, its regression cases) is narrow and works; trajectories, judges and fault injection would blur it. Rejected by the owner.
- **Fold the harness into `agent-engineering`** — different subject (how this plugin orchestrates vs how a shipped agent runs) and different triggers; one skill would fire in the wrong place.
- **A separate harness agent** — `agent-architect` already designs agents; a product-agent mode plus the skill is enough. Roster stays at one new agent.
- **Sampled online judge as the default** (vendor docs present sampling as a cost lever; their default rate was not verified) — the owner chose 100%; the skill states the cost formula and when sampling is justified.

## Consequences

- Two more skills (61) against an audit that found many skills idle; mitigated by inlining invariants into the agents that use them.
- The 100% judge default costs money at volume; the cost must be computed in the eval plan.
- Pending owner answer: the same untrusted-content rule for the plugin's OWN agents (`researcher`, gpt-*/gemini-* harnesses, `using-subteams`) — prepared separately, not in this release unless confirmed.
