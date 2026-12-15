---
skill: implement-issue
issue: 306
pr: 404
area: docs
paths: .claude/i18n/agents/reviewer.es.md, scripts/agents/check-docs.py, scripts/agents/test-i18n.sh, .claude/skills/orchestrate/test-orchestrate.sh
date: 2026-12-15
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: sonnet
role: implementer
agent_sha: 9e657c205443d8ccb0b6fbc9fe0cdb56545cb402
---
**Deviations:** `/code-review` and `/security-review` not run (tiny text/test change, sensitive path `agents` touched). My first red commit included the test-orchestrate.sh edit and red.sh rejected it (the `--lang es` run bailed instead of failing on an assertion); I moved that edit to the green commit.
**Decisions not covered:** the same wrong `refs/revision/` remains in review-pr/SKILL.es.md and subagent-contract.es.md; left out of scope. test-orchestrate.sh accepted the old Spanish form explicitly, so tightening it was needed.
**What the review found:** nothing yet.
**Proposal:** an existing test that lists both languages' accepted forms hides this class of drift; a generic en/es identifier parity check would cover the other files.
