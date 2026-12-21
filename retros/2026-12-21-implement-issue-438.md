---
skill: implement-issue
issue: 438
pr: 439
area: docs
paths: docs/decisions/kit/ADR-012-agent-memory-and-learning-on-orca.md, docs/decisions/kit/ADR-006-rules-store-for-agents.md, docs/decisions/kit/ADR-007-per-project-learning.md, AGENTS.md, .claude/skills/review-pr/SKILL.md, docs/agents/learning-event.md
date: 2026-12-21
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: implementer
agent_sha: 9e657c205443d8ccb0b6fbc9fe0cdb56545cb402
---
**Deviations:** /code-review was not run (docs-only ADR, and the worker was told not to start subagents); reviewed by hand. The first push failed CI: the ADR cited `docs/agents/learning-event.md` with backticks, and the `--small` init deletes that file, so `check-docs` of the small project failed in test-init.sh. verify.py did not catch it, because it does not run test-init.sh.
**Decisions not covered:** whether a coordinador's task counts as authorization to open an issue without showing a draft (create-issue step 7); I took it as yes. Mid-PR, the person decided the kit is English only, which conflicts with `check-docs` (Spanish sibling, heading parity, `.es` indexes); I asked, and the person chose to keep the `.es` files in this PR.
**What the review found:** nothing (no /code-review).
**Proposal:** update-docs or check-docs could warn when a kit ADR cites, in backticks, a path that the small profile deletes, before CI runs test-init.sh.
