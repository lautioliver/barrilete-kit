---
skill: implement-issue
issue: 431
pr: 462
area: docs
paths: scripts/agents/learning.py, scripts/agents/learning_propose.py, scripts/agents/test-learning-propose.sh, docs/agents/learning-event.md
date: 2026-12-23
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: haiku
role: implementer-light
agent_sha: 96fd308065f1c623c92b2fbaabed40bd746e4180
---
**Deviations:** a `tap_run` followed by `tap_check $?` checked the wrong thing (tap_run only bails on crash statuses and does not fail the case on a status mismatch). Found in the red and fixed by comparing `$TAP_RC`; the red commit was amended before it was pushed. A `printf` into a directory the test had not created crashed the red (a bail-out): moved the setup before the run. Neither changed the rule the red checks.

**Decisions not covered:** the skill does not say how a mutation that is equivalent to the code (here, removing the set member when the filter already drops those events) should be reported. I ran the mutation with the filter removed too, so the case fails on its own merits. Events with no `pr` never count toward a repeat: the issue does not settle it, so it is a question in the PR body.

**What the review found:** the owner's review of the previous tip asked for three changes (no writes into the checkout, distinct PRs, defaults kept). All three are done, one red commit per behavior change, plus a red for the usage text.

**Proposal:** `tap_run` in the skill's red rules could say explicitly that a status mismatch is not a failed case: `[ "$TAP_RC" -eq N ]` is needed for the assertion.
