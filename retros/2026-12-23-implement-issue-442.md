---
skill: implement-issue
issue: 442
pr: 461
area: docs
paths: docs/decisions/kit/ADR-012-agent-memory-and-learning-on-orca.md, lautioliver/barrilete-memory scripts/validate.py and tests
date: 2026-12-23
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: ec9905b0b2ccc515993377b8b1d066ccc4f130be
---
**Deviations:** no /code-review (the Orca worker may not start subagents): bug pass by hand. The code went mostly to barrilete-memory, which has no red.sh: the red is a commit with stub and tests, reported by hand.
**Decisions not covered:** how to do red, self-review and verify in a second repo without the kit. Left as questions in barrilete-memory#1: room messages have no link, id equals file name, fixed project list, no line length limit.
**What the review found:** a mutation run found one condition that no test could fail (dead code after strip); removed.
**Proposal:** say in implement-issue what applies when the issue's code lives in a repo without the kit.
