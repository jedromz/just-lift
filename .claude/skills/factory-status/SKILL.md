---
name: factory-status
description: Show the Just Lift factory's delivery status - every issue's stages, budgets, pending human checkpoints and session claims, or one issue in detail with metrics. Read-only.
argument-hint: "[issue-number]"
allowed-tools: Bash(factory/bin/status), Bash(factory/bin/status *)
---

# /factory-status $ARGUMENTS

!`factory/bin/status $ARGUMENTS 2>&1`

Summarise the output above for the human in a few lines: per issue, its status,
the next stage, anything **awaiting the human** (checkpoint and reason) or escalated
(which budget), flags for the merge (H3/H4), and an open PR awaiting merge (H5).
Suggest the one command that moves each issue forward (`/resume-issue <n>`,
`/deliver-issue <n>`). This skill is read-only: change no files and no state.
