---
name: new-issue
description: Draft a factory-ready GitHub issue (feature, bug or chore) from a short description, with the Product Analyst, and create it after the human confirms.
argument-hint: <description of the need>
disable-model-invocation: true
---

# /new-issue $ARGUMENTS

1. Type: `bug` for incorrect behaviour, `chore` for tooling/CI/refactoring, otherwise
   `feature`. Ask only if the description is genuinely ambiguous.
2. Spawn `product-analyst` in mode `draft` with the description (verbatim) and the type.
   It writes no files and returns a title and an issue body.
3. Show the draft and ask the human: create, edit, or cancel. Apply edits yourself.
4. Write the body to `.factory/drafts/issue-<slug>.md` (gitignored), then:
   `factory/bin/gh issue create --title "<title>" --body-file .factory/drafts/issue-<slug>.md --label type:<type> --label factory:proposed`
   Never add `factory:ready`: accepting the issue is the PO's H1 decision.
5. Exit 77 (scoped token unavailable): keep the draft file, report the missing token
   separately (see `factory/docs/github-setup.md`) and tell the human to create the issue themselves.
6. Report the issue URL and the next step: the PO labels it `factory:ready`, then `/deliver-issue <n>`.

No workflow state exists before delivery: do not run `factory/bin/state` here.
