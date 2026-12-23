---
skill: implement-issue
issue: 442
pr: 461
area: docs
paths: docs/decisions/kit/ADR-012-agent-memory-and-learning-on-orca.md, lautioliver/barrilete-memory tests/test_validate.py
date: 2026-12-23
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: ec9905b0b2ccc515993377b8b1d066ccc4f130be
---
**Deviations:** no /code-review (worker may not start subagents). One test commit was pushed before I read the mutation output, which showed a survivor; fixed in the next commit.
**Decisions not covered:** none.
**What the review found:** two behaviors of the check with no test (values never printed, control characters escaped) and an ADR note that did not say it settled the earlier text.
**Proposal:** a mutation script should exit non-zero on a survivor, so a chained commit stops.
