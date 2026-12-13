# ADR-009: session-end-reminder becomes hybrid advisory (additionalContext to the model + systemMessage to the operator), fire-once per session

**Status:** accepted — fire-once granularity revised by the 2026-07-06 amendment below (once per *changeset*, not once per session; v1.30.0); change detection widened by the 2026-12-13 amendment (v1.55.1)
**Date:** 2026-07-05

## Context

Two independent problems converged on this hook.

**1. The 1.28.0 delivery premise was wrong.** ADR-008 downgraded the hook from blocking (`exit 2`) to `{"decision":"approve","systemMessage":"…"}`, on the belief that `systemMessage` "actually reaches the model". The BACKLOG carried an honest caveat: "the model-vs-user surface wasn't pinned". Checked against the official hooks documentation (code.claude.com/docs/en/hooks.md, 2026-07-05): `systemMessage` is a **warning shown to the user only** — the model never sees it. Additionally, `decision:"approve"` does not exist on Stop (only `"block"` does), so the emitted field was schema-noise. The 1.28.0 hook therefore silently became operator-only, while the operator's actual goal was the opposite: a gentle, model-visible nudge.

**2. Live behavior of the pre-1.28.0 blocking variant confirmed the coercion failure mode.** With 1.27.0 installed, the blocking hook fired per turn on a dirty tree (Stop is per-turn, not end-of-session), fed the model an imperative numbered checklist as a block reason, and the model responded by launching unsolicited documentation work mid-task ("самодеятельность"). Observed repeatedly in a live session on 2026-07-05, including the attempt counter resetting on every user message — costing two extra hook round-trips per message.

The operator's target behavior: the model should learn, **once per session**, that undocumented edits exist, treat it as a recommendation to surface to the user — never as a work order — and the operator should get a short notice too.

## Decision

Rewrite `hooks/session-end-reminder` (v1.29.0) as follows:

- **Hybrid delivery, no decision field at all.** On fire, emit one JSON object: `{"systemMessage":"<one fixed operator line>","hookSpecificOutput":{"hookEventName":"Stop","additionalContext":"<advisory>"}}`, exit 0. `additionalContext` on Stop is documented as model-visible ("non-error feedback that continues the conversation"). Nothing blocks, ever; the attempt counter and HEAD-hash machinery stay deleted.
- **Fire-once per session.** `session_id` is extracted from Stop stdin (jq, sed fallback), sanitized by allowlist (`^[A-Za-z0-9._-]+$`, `.`/`..` rejected), and used as a marker filename under `${XDG_CACHE_HOME:-$HOME/.cache}/claude-subteams/session-end-marks/`. Marker present → silent exit before any git work. The marker is written **only when a reminder actually fires**, so silent passes never consume the slot. Markers older than 7 days are pruned opportunistically. If `session_id` is missing or unsafe, the hook falls back to firing every turn with no marker — availability wins over strict once-ness. `once: true` was not an option: it is honored only in skill frontmatter, not in plugin hooks.json.
- **Advisory texts, not checklists.** All model-facing texts open with an explicit frame — "Advisory (not a task — surface to the user, don't act now)" — state facts declaratively, and end on a passivity anchor ("Nothing to do now" / "raise it with the user"). Numbered imperative checklists and "Run the doc-agent" are gone; the authoritative checklists are referenced by skill name (`doc-quality-gate`, `decision-context`) instead of inlined. The classification logic (Cases A–D, breaking signals, doc-map NOTES rider, neutral filtering, escape hatch) is unchanged.
- **The fire-once marker doubles as loop protection**: `additionalContext` provokes one extra model turn, which produces one extra Stop — which the marker silences.

Validation: code-reviewer approved (no critical/important findings); prompt-evaluator simulated all seven model-facing texts (six terminal + NOTES rider) against happy/edge/adversarial/minimal cases — two RISK phrasings (a self-directed invitation, a missing passivity anchor) were patched before merge, including the adversarial case of a filename crafted to read as an instruction, which is defused by the don't-act frame sitting upstream of any interpolated file list.

## Consequences

- **Positive:** The model actually receives the nudge (it did not in 1.28.0); it receives it once, not every turn; the texts are engineered against the launch-unsolicited-work failure mode; the operator keeps a short notice line; schema-invalid `decision:"approve"` is gone.
- **Negative:** One extra short model turn per session when the advisory fires (inherent to `additionalContext` on Stop). If `session_id` is ever absent from the Stop payload, the hook reverts to per-turn firing (documented fallback, considered acceptable). Cross-session dirty trees re-fire once per new session by design.
- **Neutral:** The filename `session-end-reminder` remains a misnomer (Stop is per-turn); kept for hooks.json wiring stability. ADR-008's Bash record-guard half is untouched; only its delivery-channel half is superseded.

## Related

- Supersedes the delivery half of [ADR-008](008-session-end-reminder-nonblocking.md).
- BACKLOG "session-end-reminder systemMessage rendering" spot-check → resolved by documentation verification (user-only surface), closed by this redesign.

## Amendment — 2026-07-06 (v1.30.0): once per changeset + standing doc-hygiene recommendation

Operator feedback after one day live: once-per-session can go blind in long sessions (the operator's bot sessions run up to ~24h) — an advisory consumed in the morning silences genuinely new undocumented work in the evening. Per-turn firing stays rejected (each fire costs an extra model turn; habituation kills the signal). Revised to **once per changeset**:

- The marker now stores the bare list of non-doc changed files at the last fire (empty for NOTES-only / not-a-git fires) instead of being an empty flag. Written atomically (tmp + `mv -f`).
- The marker-exists early-exit is gone; classification always runs. Before firing, `_remind()` gates: marker fresh (younger than the cooldown — default 45 min, `CLAUDE_SUBTEAMS_DOC_REMIND_COOLDOWN_MIN`, validated positive integer) → silent; no file in the current set that the stored set lacks → silent; otherwise fire and overwrite the marker with the current set. A shrinking set (files got documented/committed) never re-fires; a missing `find` degrades to "cooldown elapsed" — the fail-toward-reminding direction.
- Known accepted consequences: NOTES-only / not-a-git advisories don't repeat on their own (empty current set can never contain a new file); a NOTES-only fire can delay the first real code advisory by up to one cooldown window — still strictly better than the 1.29.0 baseline, where any first fire silenced the whole session. No upper bound on the cooldown by choice: a huge value just degrades to once-per-session.
- **Standing recommendation restored** (the useful spirit of the pre-1.28 blocking hook, minus the coercion): every terminal advisory now ends with "Standing recommendation: when the current piece of work wraps up, offer the user a doc update (decisions journal, CHANGELOG, descriptive sections) rather than starting one unprompted." Leads with the offer-framing, not an imperative, on prompt-evaluator advice; the evaluator passed all six variants post-append, including repeated-delivery accumulation.

Validation: developer smoke suite (8 scenarios: first fire, same-state silence, fresh-marker suppression, aged re-fire, shrinking set, cooldown override, no-session_id fallback) + orchestrator re-run after review fixes; code-reviewer approve (no critical/important; atomic write and explicit empty-list arg adopted from its suggestions); prompt-evaluator PASS on the appended sentence and the updated operator line.

## Amendment — 2026-12-13 (v1.55.1): the reminder sees committed, cross-repo and worktree work

**Problem (measured on the operator's machine).** The last fire was on 2026-12-10, although a lot of code was written after it. The hook looked only at the session repo's uncommitted changes, and three normal workflows hid every change: (1) the commit gate makes committing inside the same turn the normal flow, so the tree is clean at Stop; (2) the session works in another repo than the one it started in; (3) in worktree mode (`CLAUDE_SUBTEAMS_MULTI_INSTANCE=1`) the work lives in a linked worktree that is landed and removed, the P1 registry (relative to the cwd repo) never matches, and an empty registry under multi-instance means silence. Reproduced with the 1.55.0 hook: a dirty control fires; MI without a registry, a commit within the turn, and the live session itself are all silent.

**Decision.**
- `post-edit-check` also files every Edit/Write in a second per-session registry, `session-files/<session_id>`: main worktree root, path in repo, the file's worktree root, and the time of the first edit minus 60 s (the hook is async; a commit can land before it runs). Files outside a git repo or with a tab/newline in the path are skipped.
- `session-end-reminder` reads it. A filed path counts when it is dirty now, or a commit on a local branch or HEAD touched it at or after both its first edit and the start of the current window. Queried in the file's own worktree while it still exists, else in the main worktree (landed-and-removed worktrees). One `status` and one `log` per worktree. The set is merged with the unchanged porcelain/P1/MI pass.
- **Window.** It starts at the last fire (marker mtime) or the last silent pass that found the work documented (`<session_id>.window`). Without it, one `.md` edited on day 1 of a bot session would mark that repo documented for the rest of the session. Uncommitted files obey it too: a file last touched before the window — or, in the first window, before the session's first edit — is left out (one `stat` call for the list), so a notes file left uncommitted for weeks does not document new code.
- **Docs count per repo**; a repo with no tracked `.md` at all is not nagged (same spirit as "never push a project to invent a doc map").
- **Case C (code + docs) is silent now**, except breaking signals without a CHANGELOG.md update. It used to say "expected end state" or "CHANGELOG updated — good, no action required" — nothing to act on, yet in the bot every fire costs a full extra turn (BACKLOG, item on dropping "repeat your final answer verbatim").
- Case D lists at most 30 files; the marker keeps the full set. Classification runs in one awk pass (per-file shell pipelines took ~10 s on 300 files on a slow box — over the hook timeout). No bash-4 features: macOS runs hooks under `/bin/bash` 3.2; a test greps the hooks for them.

**Alternatives.** A HEAD-sha baseline per session — rejected: the async `post-edit-check` can run after the commit, and a sha does not survive landing into another branch. "Any file the session edited" without the git cross-check — simpler, but blames reverted and discarded edits. `git log --all` — rejected for local branches + HEAD: remote-tracking refs bring in other people's commits to the same paths.

**Accepted limits.** Files created by Bash with their original mtimes kept (`cp -p`, `tar x`, `rsync -t`) fall out of the window once one exists. Edits made through Bash (`sed -i`, generators) are not in the registry — they count only while uncommitted in the session repo. Another instance's later commit to a file this session also edited counts as this session's. A rename after the edit, or a path git C-quotes (`"` or `\`), is not matched. Merge commits are not listed by `log --name-only`; a change that exists only in a merge resolution is missed.

**Cost.** The hook will fire again where it was silent (the point of the fix); in the operator's bot every fire costs ~13 s and a repeated answer — the BACKLOG item stays open for that. Silent pass: ~0.5 s vs ~0.3 s before (one `status` + one `log` per worktree the session touched).

**Validation.** `scripts/test-hooks.sh` section `docremind` (24 checks, run under gawk and mawk): 11 fail against the 1.55.0 hooks (negative control), all pass now; three mutants (the mtime filter off, the filter applied to docs only, Case B not moving the window) each turn their guarding check red. Native review: code-reviewer + devils-advocate; their findings (bash 3.2, timeout, sticky docs, `--all`, Case C noise, registry pruning, no-docs repos, macOS symlinked TMPDIR in tests) were fixed before release.
