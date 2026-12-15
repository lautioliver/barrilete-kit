---
skill: implement-issue
issue: 395
pr: 406
area: docs
paths: README.md, AGENTS.md, docs/llms.txt, CHANGELOG.md
date: 2026-12-15
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: session
---
**Deviations:** the PR opened with the approval of the AGENTS.md paragraph (sensitive path `agents`) still pending, and says so. `test-init.sh` was left to CI. I first ran `test-i18n.sh` with a wrong path and my grep hid the error; noticed when writing the PR and ran it again.
**Decisions not covered:** the skill has no step for an issue whose main work is a live pilot with the person: the docs were written first, then the pilot, then the docs were adjusted.
**What the review found:** nothing.
**Proposal:** the worktree lock belongs to the session's process, so a restarted session leaves it `stale` and the worktree looks free while it holds unfinished work (seen in the pilot: the encargado proposed #397 there). Treat a `stale` worktree whose branch has commits and no PR as busy, or ask the person.
