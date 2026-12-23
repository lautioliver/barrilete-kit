---
skill: implement-issue
issue: 431
pr: 462
area: docs
paths: scripts/agents/learning_propose.py, scripts/agents/learning.py, scripts/agents/test-learning-propose.sh, docs/agents/learning-event.md
date: 2026-12-23
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: haiku
role: implementer-light
agent_sha: 96fd308065f1c623c92b2fbaabed40bd746e4180
---
**Deviations:** none of the skill's steps was skipped. The red was made before the change, validated with red.sh, and each new case was checked to fail on the code without the change. One case was renamed in the implementation commit (its title still said "PRs"); no behavior changed.

**Decisions not covered:** the skill does not say how to label a red commit whose only case passes on the code (a guard case that the change will make meaningful). I kept it in the red commit and listed it as a guard in the PR; the red block lists only the failing cases.

**What the review found:** no review this round; the owner's decision (task_id counts as a PR for events with no PR) is applied and documented.

**Proposal:** the skill could say that the mutation check should be run on a copy, as the kit's tests do, and that a mutation which only trips a bail-out counts as caught only when a named case fails.
