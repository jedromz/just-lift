# Delivery records

One directory per issue, `<issue>-<slug>/`, created by `factory/bin/state init`.

| File | Written by | Notes |
|---|---|---|
| `01-requirements.md` | product-analyst | template: `factory/templates/01-requirements.md` |
| `02-architecture.md` | software-architect | |
| `02-ux.md` | ux-designer | skipped when the stack has no UI |
| `03-implementation.md` | developer | |
| `04-qa-r<k>.md` | qa-engineer | one file per round, never overwritten |
| `05-review-r<k>.md` | code-reviewer | one file per round, never overwritten |
| `state.json` | `factory/bin/state` only | workflow state; committed at every transition |
| `events.jsonl` | `factory/bin/state`, `factory/bin/event`, hooks | append-only, schema-restricted metadata |

Nothing here may contain credentials, personal data or conversation transcripts;
checkpoint commits are scanned and refused if they do.
