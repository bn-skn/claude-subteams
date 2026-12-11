# Roadmap: <PROJECT_NAME>

<!-- subteams:roadmap -->
> STATUS: TEMPLATE — not yet populated
> Last synced: <YYYY-MM-DD> · Spec: docs/SPEC.md

<!--
  Project-level plan of record (living-plan §7). Three levels:
    Milestone (a release or phase)  →  Sector (a functional area, same names as in docs/SPEC.md)  →  Item
  An item that needs more than one dispatch gets its own plan under docs/plans/active/ — link it;
  the plan holds the tasks, this file holds the item and its status.
  Status tokens (exactly): DONE | WIP | TODO | BLOCKED — trailing, after a separator ("— DONE").
  Unknown acceptance: **TBD — unresolved**, never invented. Ideas not scheduled into a milestone live in
  docs/BACKLOG.md, not here. Validate: scripts/check-plan.sh. Remove the STATUS sentinel once filled in.
-->

## Rollup

| Milestone | Items | DONE | WIP | TODO | BLOCKED | Target |
|-----------|------:|-----:|----:|-----:|--------:|--------|
| M1 — <name> | 0 | 0 | 0 | 0 | 0 | <date or condition> |

## M1 — <milestone name>

Goal: <one line — what is true for the user when this milestone is done>

### <Sector name>
- [ ] <item: an outcome, not an activity> — TODO — plan: docs/plans/active/<file>.md
- [ ] <item> — BLOCKED — blocker: <text> — owner: <who>
- [x] <item> — DONE — <YYYY-MM-DD>, <commit or PR>

<!-- Repeat sectors per milestone, milestones in delivery order. A milestone is DONE when all its items are DONE. -->
