---
issue: <number>
stage: architecture
impact: low   # low | high — high stops at H2 (see checklist)
---

# Architecture — #<number>

## Impact checklist (any "yes" => impact: high)
- [ ] New module or change to module boundaries
- [ ] Persistence schema change affecting shipped data (migration)
- [ ] Reverses an accepted ADR
- [ ] Platform / minimum OS change
- [ ] New cross-cutting pattern (navigation, concurrency, persistence access)
- [ ] New external dependency (also flags H4)

## Design
<!-- Modules/files touched, types, data flow. Decisions + rationale. -->

## Technical assumptions taken autonomously

## ADRs
<!-- New/updated ADRs in docs/adr/ (status accepted-by-factory unless impact high). -->
