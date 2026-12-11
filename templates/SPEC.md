# Specification: <PROJECT_NAME>

<!-- subteams:roadmap -->
> STATUS: TEMPLATE — not yet populated
> Last synced: <YYYY-MM-DD> · Roadmap: docs/ROADMAP.md

<!--
  Living requirements spec (living-plan §7) — the project's ТЗ that stays true: what the product must do
  NOW, plus what is planned, sector by sector. Each line is a requirement someone can check. Updated in the same change that alters described behavior — not rewritten from scratch.
  [x] = shipped and verified (tests, a review or a run). [ ] = planned (link the roadmap item). A line that stops being true is
  edited or removed in the same change. Never describe behavior nobody verified; unknown → **TBD — unresolved**.
  Design rationale lives in ADRs (docs/adr/), structure in docs/ARCHITECTURE.md — link, do not copy.
  Remove the STATUS sentinel once filled in.
-->

## Purpose

<who uses it, for what, in two or three sentences>

## Sectors

### <Sector name>

<one line: what this area is responsible for>

- [x] <requirement, stated as checkable behavior> — <plan, commit or ADR>
- [ ] <planned capability> — roadmap: M<n>
- Constraints: <limits, performance, security, data rules that apply to this sector>

<!-- One section per functional area. Sector names match docs/ROADMAP.md. -->

## Non-functional requirements

<cross-cutting, measurable: performance, reliability, security, data retention, compatibility. In docs/ROADMAP.md this is the sector `NFR`>

- [x] <requirement with a number or a check> — <how it is verified>
- [ ] <target not yet met> — roadmap: M<n> / NFR

## Interfaces

<public API, CLI, events, file formats — link the source of truth (docs/openapi.yaml, schema files)>

## Out of scope

- <what the product deliberately does not do>
