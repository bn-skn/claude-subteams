---
name: cross-review
description: "Orchestrates parallel GPT + Claude critics to break model-monoculture blind spots in code and architecture review."
---

# Cross-Review

## 1. When to Use This Skill

1. User explicitly requests `/cross-review` on a diff or set of files.
2. User triggers `/rescue` — Claude is stuck on a bug and needs Codex to take over.
3. Cross-review trigger, on any pipeline: security boundary (auth, crypto, key handling, injection surface) · money (payments, billing, charge or pricing calculations) · breaking or public contract change (Class 4 per `doc-quality-gate`, public API) · data schema change · destructive migration. This list is narrower than the `using-subteams` §6 artifact risk-triggers: a new dependency, ambiguous intent or a large blast radius alone do not add cross-model lanes.
4. Full pipeline (including Full + Architecture): Step 6 code review and Step 3 plan defense (item 9).
5. New service bootstrap — first review of a net-new system (normally already Full + Architecture).
6. Cross-review is for meaningful reviews (the triggers above), not an automatic hook on every trivial commit — invoke it when you are actually reviewing, not on every save. This is about relevance, not rationing: when cross-review runs, run the full critic set.
7. **Scope of the default (operator decisions 15.07.2026, narrowed 29.10.2026):** the GPT critics are a default for items 1 and 3–5 and on an explicit request ("cross-review", `/cross-review`, "three-model review"). On the Standard pipeline with no item-3 trigger they are not dispatched — `code-reviewer` (+ `devils-advocate` for non-trivial logic) is the review there. When a cross-review does run and Codex is available, GPT critics sit ALONGSIDE the Claude critics as equal-rank reviewers, not an optional add-on. Unavailability degrades to Claude-only without blocking and is stated in the summary. This is a pipeline-stage default, not a commit gate (Critical Rule 6).
8. **Gemini third lane (operator decisions 22.07.2026, scoped 29.10.2026 — same scope as item 7):** when a cross-review runs and `agy` is available, the Gemini review lane runs ALONGSIDE the Claude and GPT critics — three model families whenever possible. Like the GPT critics, it is not dispatched by default on the Standard pipeline. Default method is the direct call (§3.1); spawn `gemini-code-reviewer` only for context isolation. Unavailability degrades to the remaining families without blocking and is ALWAYS surfaced in the final summary — a missing lane must never read as "all models agreed". The Claude critics remain the PRIMARY reviewers in every configuration — the Gemini lane never outranks or replaces them, and its findings never override native findings (disagreements go through §3.2 escalation like any cross-model conflict).
9. **Plan-defense lane (default on Full pipeline Step 3 — operator decision 22.07.2026):** cross-model critique is not only for code. On the Full pipeline's Step 3 (Plan Defense — see `using-subteams`), the plan DOCUMENT is challenged by GPT and Gemini alongside the native `devils-advocate` + `architecture-guard`, whenever Codex/`agy` are available. Same hierarchy, merge, and escalation rules as code review; mechanics in §3.4. This default is automatic WITHIN the Full pipeline's Step 3 only — no conflict with item 6 or Critical Rule 6: plan defense is a pipeline gate on meaningful work, never a per-commit hook.

## 2. Model and Effort Policy — Read This First

**How the model is selected:**

- **Default:** whatever model the Codex CLI is configured to use (`~/.codex/config.toml`). Both GPT critics call `scripts/codex/run.sh`, which does NOT pass `-m` unless `CROSS_REVIEW_MODEL` is set, so Codex uses its own configured default natively.
- **Optional pin:** set `CROSS_REVIEW_MODEL=<model>` in the environment to lock a specific model for both agents at once, without any agent file edits.
- **Effort:** same idiom as the model above — the runner passes `-c model_reasoning_effort` only when `CROSS_REVIEW_EFFORT` is set; otherwise it passes nothing and Codex applies whatever its own config resolves (`model_reasoning_effort`, profile-scoped keys included). No TOML parsing in the plugin, no forced fallback. To control depth, set `model_reasoning_effort` in your Codex config (recommended `high` or above) or set `CROSS_REVIEW_EFFORT=<level>` to override per run.

```
# Optional overrides — only set these if you want to deviate from Codex CLI defaults
CROSS_REVIEW_MODEL=<specific-model>   # pin a model; omit to use Codex CLI default
CROSS_REVIEW_EFFORT=high              # override effort; unset → Codex uses its own config
```

**Why this matters:** Codex's bare default can be low or no reasoning effort, producing shallow reviews equivalent to a quick scan. High effort enables multi-step reasoning over the diff, which is the whole point of cross-review. The plugin no longer forces this — set `model_reasoning_effort = "high"` (or higher) in your Codex config so every Codex call including cross-review runs deep, or set `CROSS_REVIEW_EFFORT` for a per-run override.

**Severity normalization (apply when merging findings across model families):**

| Claude critic scale | GPT critic scale | Unified scale |
|---------------------|-----------------|---------------|
| Critical | critical | **critical** |
| Important | high | **high** |
| Suggestions | medium | **medium** |
| — | low | **low** |
| — | blocking (devils-advocate) | **critical** |
| — | significant | **high** |
| — | worth-considering | **medium** |

**Invocation invariant — every `codex exec` call runs with `< /dev/null`.** For the two GPT critics it lives in one place, `scripts/codex/run.sh` (plus a `timeout` ceiling, `CROSS_REVIEW_TIMEOUT`, default 900 s); a hand-written call (§4, §5) carries it too. Without it Codex blocks forever on `Reading additional input from stdin...` when launched from an agent's Bash tool (stdin open, no EOF): no error, no output, the lane never returns (measured 06.10.2026, ~50 min lost). Never combine it with `-` (read prompt from stdin). Scope is `codex` ONLY — **the Gemini lane is the opposite:** `scripts/gemini/agy-run.sh` reads the prompt FROM stdin, so `agy-run.sh < /dev/null` exits 2 (`пустой промпт`) and kills the third lane.

**Maintenance note:** To upgrade the model or change reasoning effort, edit your Codex CLI config (`~/.codex/config.toml`) — the critics inherit both automatically, exactly as Codex resolves them (profiles included); no plugin edit needed. Use `CROSS_REVIEW_MODEL` / `CROSS_REVIEW_EFFORT` only to pin model/effort temporarily. Verify the configured model and effort with:
```bash
codex exec -s read-only --skip-git-repo-check "Return your model name and reasoning effort level as JSON." < /dev/null
```

**Gemini lane model policy (differs from Codex by design):** `gemini-code-reviewer` passes `--model` explicitly with the strongest available Gemini, auto-detected from `agy models` by `scripts/gemini/agy-run.sh -r` (tier Pro > Flash > other, then highest version, then effort High > Medium > Low; overrides: `CROSS_REVIEW_GEMINI_MODEL=<display label>` for this lane, `GEMINI_PRO_MODEL=<display label>` for all Gemini lanes). If detection fails the lane runs on the settings default and reports `DEGRADED`. It is not inherited from config because agy's own settings default is the fast Flash tier — right for the analyst role, too shallow for review when a stronger Gemini exists — and agy has no per-role config. agy accepts ONLY display labels; slugs are silently ignored (the agent log-verifies the actual model after every call). There is no separate effort env — effort is part of the label.

**Agents implementing this policy:** `agents/gpt-code-reviewer.md` · `agents/gpt-devils-advocate.md` (both through `scripts/codex/run.sh`: fixed role prompt + JSON schema inside the script, the caller passes only the target; exit codes in its header) · `agents/gemini-code-reviewer.md` (third lane when agy is available and a cross-review runs — §1.8)

## 3. Trigger: `/cross-review`

### 3.1 Dispatch (parallel)

Dispatch the FULL critic set in parallel — both model families together — for complete cross-model coverage:
1. Claude critics: `code-reviewer` + `devils-advocate`.
2. GPT critics: `gpt-code-reviewer` + `gpt-devils-advocate`.
3. All four receive the same diff/file context. Write sets are empty — all read-only. The GPT briefs also carry `Runner: <this plugin's root>/scripts/codex/run.sh` (the skill's base directory is the plugin's `skills/cross-review/`) — a subagent's shell may not have `CLAUDE_PLUGIN_ROOT`, and the agent's cache fallback picks the newest installed copy, not necessarily this one.

When a cross-review runs, dispatch all four. Do not drop GPT critics to conserve quota — full coverage is the point of a cross-review.

**Fifth critic (when agy is available — §1.8):** run the Gemini lane in the same round. Default method is a DIRECT call — the orchestrator runs `${CLAUDE_PLUGIN_ROOT}/scripts/gemini/review.sh [BASE] -o <file>` via Bash while the other critics run as subagents, then merges the JSON findings from the file. Spawn the `gemini-code-reviewer` agent instead only for context isolation. Skip only when agy is genuinely unavailable — then run four critics and state the missing lane. Either way it is additive — never a substitute for either other family.

**Reviewer-name rule (harness quirk):** in harnesses where a custom spawn name overrides `agent_type` in the hook payload (observed in teammate mode), the review-gate matches a reviewer by the substring `code-reviewer` — so spawn review agents with no custom name, or a name containing `code-reviewer`. An unrelated custom name hides the review from the gate.

### 3.2 Merge Results

1. Collect all findings. Normalize severity to the unified scale from Section 2 before comparing.
2. **Escalation rule (load-bearing — deterministic):** any finding at `critical` or `blocking` severity from EITHER model family triggers immediate human review. Do NOT auto-resolve. This rule takes precedence over all others.
3. **Intersection heuristic:** where both families independently raise the SAME `file:line` or the SAME named risk, label it high-confidence and surface it prominently. Do NOT force matches across different granularity levels — different severity words on different aspects of the same file are not a match.
4. **Union rule:** findings from only one model family are still valid — list them with their source. Neither family is a superset of the other.
5. **Non-critical disagreements:** note both perspectives in the merged report; the developer decides.

### 3.3 Merged Report Format

```
## Cross-Review Report
### Escalated — human decision required before merge
- [file:line] critical/blocking finding. Sources: <agent(s)>.
### High-Confidence (both model families, same file:line or named risk)
- [file:line] Issue. Sources: <agent> + <agent>.
### Claude-Only Findings
- [file:line] Issue. Source: code-reviewer | devils-advocate.
### GPT-Only Findings
- [file:line] Issue. Source: gpt-code-reviewer | gpt-devils-advocate.
### Gemini-Only Findings (when the third lane ran)
- [file:line] Issue. Source: gemini-code-reviewer.
### Cross-Review Skipped (if applicable)
- Reason: Codex unavailable. Claude critics ran; results are single-model.
- Reason: Gemini lane skipped — agy unavailable (<reason>). Claude/GPT findings stand; the report is two-model, not three.
```

When any requested lane degraded (Codex OR Gemini), the orchestrator MUST carry that line into its final user-facing summary — a missing lane must never read as "all models agreed".

### 3.4 Plan Defense (cross-model critique of the plan document)

On the Full pipeline's Step 3 (`using-subteams`), the same cross-model machinery applies to the **plan document** instead of a diff:

1. **GPT lane:** dispatch `gpt-devils-advocate` with the plan file as read-only input — it challenges the design/plan, not code (the agent passes the plan path as the runner's `--target`; the brief carries the `Runner:` line as in §3.1; see `agents/gpt-devils-advocate.md`).
2. **Gemini lane:** DIRECT call — `"${CLAUDE_PLUGIN_ROOT}/scripts/gemini/agy-run.sh"` with the plan file and a plan-critique prompt, `-o <file>` for on-disk output where `<file>` is a UNIQUE per-run path (`mktemp`-style — parallel lanes writing a static name clobber each other). Use `agy-run.sh` (the generic runner), NOT `review.sh` — the review script materializes a git diff, which a plan document is not. **Output contract:** the prompt MUST demand the same findings JSON the code lane uses (`{"findings":[{"severity":"critical|high|medium|low","target":...,"issue":...}],"summary":...}`) so results enter the shared severity normalization; empty or non-JSON output → `gemini-plan-unavailable` degradation per §6.4, never hand-waved into the merge.
3. **Merge, severity, escalation:** identical to §2 (severity normalization) and §3.2 (critical/blocking from either family → human decision). Native critics stay PRIMARY; cross-model findings are additive and never override them.
4. **Report:** reuse the §3.3 sections, marked "plan defense" (Escalated / High-Confidence / Claude-Only / GPT-Only / Gemini-Only). A degraded lane is stated in the summary — a silent skip must never read as a clean plan.
5. **Loop-back (bounded, re-reviewed):** if the critics surface an unknown (unfamiliar API, questionable pattern, unweighed alternative), the orchestrator returns to `live-research` / `researcher`, resolves it, and updates the plan. A materially updated plan gets its CHANGED sections re-defended by devils-advocate (plus architecture-guard when it raised the issue) — the cross-model lanes are not re-run on a re-defense round, including for an issue raised only by GPT or Gemini (`using-subteams` §6, Review of fixes); that re-defense completes the round — research must never become a bypass that ships an unreviewed plan mutation straight to implementation. Hard cap: 2 rounds total, mirroring the review-round cap in §8 Critical Rule 9. If the unknown is still unresolved at the cap, record it and escalate to the human before implementation — do not proceed silently.

## 4. Trigger: `/rescue`

Use when Claude has been debugging a problem across multiple turns without resolution.

1. Run availability check first: `command -v codex` and `codex login status`. If either fails, skip to step 5.
2. Gather all relevant files and the symptom description.
3. Invoke Codex. Do not auto-retry the same call on a non-zero exit (that just burns a failed call) — but you may run `/rescue` again with refined context if the first diagnosis missed:

```bash
MODEL_FLAG=()
[ -n "${CROSS_REVIEW_MODEL:-}" ] && MODEL_FLAG=(-m "$CROSS_REVIEW_MODEL")
# Reasoning effort: pass CROSS_REVIEW_EFFORT when set, else nothing so Codex reads its own config.
EFFORT_FLAG=()
[ -n "${CROSS_REVIEW_EFFORT:-}" ] && EFFORT_FLAG=(-c model_reasoning_effort="$CROSS_REVIEW_EFFORT")

codex exec "${MODEL_FLAG[@]}" "${EFFORT_FLAG[@]}" \
  -s read-only \
  "<symptom description> — files: <list>. Diagnose the root cause and propose a concrete fix. You may read files in read-only sandbox." \
  < /dev/null
```

4. Present Codex's diagnosis to the human. Implement the proposed fix yourself after human confirmation — do not let Codex write to the repo directly.
5. If Codex is unavailable or the one attempt fails: acknowledge, explain, ask the human for additional context to try a different approach. Do not retry.

## 5. Running Any Agent Through GPT (Optional Escape Hatch)

The two named GPT critics (`gpt-code-reviewer`, `gpt-devils-advocate`) are the standing pairs. For any other specialist role — security-auditor, test-engineer, architecture-guard, design-critic, prompt-evaluator — you can cross-check on GPT using the same invocation pattern. This is opt-in: the user asks for it explicitly (e.g., "cross-check the security audit on GPT"), not a default step.

**Generic pattern** — the conventions of `scripts/codex/run.sh` (the standing critics' runner) with your own role mandate and schema: availability check, flags only when the env is set, read-only sandbox, `timeout`, `< /dev/null`, one validation path for non-zero exit and empty/invalid JSON:

```bash
command -v codex >/dev/null || { echo "Status: cross-review-unavailable (codex not on PATH)"; exit 0; }
codex login status 2>&1 </dev/null | grep -q "Logged in" || { echo "Status: cross-review-unavailable (codex not authenticated)"; exit 0; }  # status prints to stderr

WORK=$(mktemp -d "${TMPDIR:-/tmp}/gpt-generic-XXXXXX"); trap 'rm -rf "$WORK"' EXIT
# Define a schema appropriate for the specialist role
cat > "$WORK/schema.json" << 'SCHEMA'
{"type":"object","properties":{"findings":{"type":"array","items":{"type":"object","properties":{"severity":{"type":"string","enum":["critical","high","medium","low"]},"target":{"type":"string"},"issue":{"type":"string"},"why_claude_might_miss":{"type":"string"}},"required":["severity","target","issue","why_claude_might_miss"]}},"summary":{"type":"string"}},"required":["findings","summary"]}
SCHEMA

MODEL_FLAG=(); [ -n "${CROSS_REVIEW_MODEL:-}" ] && MODEL_FLAG=(-m "$CROSS_REVIEW_MODEL")
EFFORT_FLAG=(); [ -n "${CROSS_REVIEW_EFFORT:-}" ] && EFFORT_FLAG=(-c model_reasoning_effort="$CROSS_REVIEW_EFFORT")

TMO=(); command -v timeout >/dev/null && TMO=(timeout -k 10 "${CROSS_REVIEW_TIMEOUT:-900}")  # no timeout binary → no ceiling
"${TMO[@]}" codex exec "${MODEL_FLAG[@]}" "${EFFORT_FLAG[@]}" \
  -s read-only --output-schema "$WORK/schema.json" -o "$WORK/out.json" \
  "<Role mandate for this specialist — e.g., 'You are a security auditor...' — plus the files/diff to examine. Ask for findings the Claude specialist is statistically likely to miss from a different training distribution. Return JSON matching the schema.>" \
  < /dev/null
RC=$?
if [ "$RC" -ne 0 ] || ! jq -e 'type == "object"' "$WORK/out.json" >/dev/null 2>&1; then
  echo "Status: cross-review-unavailable — codex exit $RC or empty/invalid JSON. Claude specialist findings stand alone."
  exit 0
fi
cat "$WORK/out.json"
```

**Rules for generic invocations:**
- Do NOT create a new agent file for each specialist role — use this pattern directly.
- Apply the same availability check, read-only sandbox, one-call-per-review, and no-auto-retry rules as the standing critics.
- Merge findings using the same escalation and union/intersection rules from Section 3.2.
- The Claude specialist's output still stands — GPT findings are additive, not a replacement.

## 6. Fallback and Reliability

1. If `codex` is not on PATH, not authenticated, exits non-zero, **hangs without returning** (the known trigger is a missing `< /dev/null` — see §2; a hang produces no error and no output, so it looks like a slow model rather than a failure), OR exits zero but returns empty/invalid output (died mid-generation): skip GPT critics, log the reason, run Claude critics only. The runner `scripts/codex/run.sh` caps the call with `timeout` and validates the structured output after a zero exit; the agents downgrade any non-zero runner exit to `cross-review-unavailable` — a mid-run collapse is reported loudly, never mislabeled as findings. NEVER block the main pipeline — Claude critics are always sufficient to proceed.
2. Do NOT auto-retry a failed Codex call — a non-zero exit means skip and report, not loop on the same call.
3. For awareness, not as a limit: ChatGPT Plus uses a 5-hour shared bucket across CLI and web. Run the full critic set whenever cross-review fires — do not ration GPT calls. If the human reports ChatGPT being throttled, pause Codex calls and notify; that is a reaction to a real signal, never a pre-emptive cap.
4. **Gemini lane fallback (same shape as Codex):** `agy` missing, unauthenticated, non-zero exit, timeout, tool soft-deny, or zero-exit-but-empty/invalid-JSON → the agent returns `gemini-review-unavailable` with the reason; the review proceeds on Claude (+GPT) findings. **Notification is mandatory, not optional:** the degradation line goes into the merged report AND into the orchestrator's final user-facing summary. No auto-retry (single timeout retry inside the agent only). Gemini runs on a consumer-preview quota that can change without warning — treat repeated unavailability as a signal to tell the operator, not something to quietly absorb.

## 7. Red Flags

| Pattern | Why It Is Wrong | Correct Action |
|---------|-----------------|----------------|
| Running cross-review automatically on every trivial commit | Adds latency and noise to changes that don't need a second model | Invoke when actually reviewing — explicit triggers and high-risk changes |
| Dropping a GPT critic to "save quota" | Defeats cross-model coverage — the user opted into the full set | Run all four critics whenever cross-review fires |
| Hardcoding a model name in agent files | Creates drift; model name baked into agent files silently persists after a CLI config change | Change the default in `~/.codex/config.toml`; agents inherit it. Use `CROSS_REVIEW_MODEL` to pin temporarily |
| Auto-resolving a critical disagreement between model families | Two models disagreeing on critical/security = genuine ambiguity | Escalate to human; do not merge until addressed |
| Auto-retrying Codex after a non-zero exit | Looping on a failed call wastes it and can cascade errors | Log unavailable, proceed with Claude critics, notify human |
| Treating GPT findings as a superset of Claude findings | Different models miss different things; neither is complete | Use intersection for confidence, union for coverage |
| Skipping availability check before Codex call | Network or auth failure will produce a cryptic error mid-review | Always run `command -v codex && codex login status` first |
| Calling `codex exec` without `< /dev/null` | Codex blocks forever on `Reading additional input from stdin...` when the caller leaves stdin open with no EOF — which is how an agent's Bash tool launches it. No error, no output: the lane never returns and silently eats the whole review budget (measured 06.10.2026, ~50 min) | Run the two critics through `scripts/codex/run.sh` (the redirect lives there); end every hand-written `codex exec` (§4, §5) with `< /dev/null`. Do NOT generalize to the Gemini lane — `agy-run.sh` reads the prompt FROM stdin and dies on that redirect |
| Letting Codex write to the repo during /rescue | Codex operates in read-only sandbox; changes must be reviewed | Always use `-s read-only`; implement fixes yourself after human confirmation |

## 8. Critical Rules

1. MUST invoke Codex with `-s read-only`. Pass `-c model_reasoning_effort="$CROSS_REVIEW_EFFORT"` only when `CROSS_REVIEW_EFFORT` is set, and `-m "$CROSS_REVIEW_MODEL"` only when `CROSS_REVIEW_MODEL` is set — otherwise pass neither and let Codex resolve model and effort from its own config. Never hardcode a model name or effort level in agent files.
2. SHOULD run cross-review at `high` reasoning effort or above — Codex's bare default can be a shallow scan. The plugin does not force this; configure `model_reasoning_effort` in `~/.codex/config.toml` (or `CROSS_REVIEW_EFFORT`) so reviews run deep.
3. ALWAYS run availability check before invoking Codex.
4. NEVER block the main pipeline when Codex is unavailable.
5. NEVER auto-resolve critical/blocking cross-model disagreements — escalate to human.
6. NEVER run cross-review as a default commit gate.
7. MUST keep model and effort sourced from the Codex config (`~/.codex/config.toml`) or the `CROSS_REVIEW_MODEL` / `CROSS_REVIEW_EFFORT` env vars — those are the single source of truth for both (the no-hardcode mandate is in Rule 1).
8. NEVER allow Codex to write to the repository — read-only sandbox always.
9. MUST cap cross-model rounds at 1-2 — no Claude↔GPT debate loops. Native delta rounds on fixes follow `using-subteams` §6 Review of fixes (up to three).
10. MUST end every `codex exec` with `< /dev/null`; MUST NOT apply that redirect to the Gemini lane (`agy-run.sh` takes the prompt on stdin). Rationale and measurement: §2.

## 9. Agent Reference

| Agent | Role | Pairs with Claude critic |
|-------|------|--------------------------|
| `gpt-code-reviewer` | Concurrency, numeric, platform, spec-drift, resource lifecycle bugs | `code-reviewer` |
| `gpt-devils-advocate` | Abstraction boundaries, implicit contracts, failure model, composability | `devils-advocate` |
| `gemini-code-reviewer` | Third-model lane — independent Gemini judgment on the same diff (when agy is available and a cross-review runs, Section 1 item 8) | `code-reviewer` (additive) |
