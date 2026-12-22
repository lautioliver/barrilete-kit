---
skill: implement-issue
issue: 444
pr: 451
area: docs
paths: scripts/agents/learning.py, scripts/agents/test-learning.sh, .claude/skills/review-pr, .claude/agents/reviewer.md, docs/decisions/kit/ADR-012
date: 2026-12-22
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: ec9905b0b2ccc515993377b8b1d066ccc4f130be
---
**Deviations:** none from the skill. The red tests of the code-review round went in a second red commit; the PR's red block carries the first one.
**Decisions not covered:** where the emit runs (a `learning.py emit-findings` subcommand that parses the published file, run by whoever publishes); idempotency was left out on purpose (running twice counts twice, said in the skill).
**What the review found:** /code-review found 5: `pr` rejected inside a bk task, `[x]`/links counted as tags, the error blaming the review for a missing classes.yml, UsoError order (all fixed with tests). CI then caught that test-init runs test-learning.sh in a small install without docs/agents/classes.yml (a test copying a repo file crashed): fixtures, not repo files, in tests that test-init also runs. Also a skill line that mentions the classes file path makes check-docs/test-classes count extra errors.
**Proposal:** a note in implement-issue that tests copied into installs by test-init must not depend on repo files outside scripts/agents.
