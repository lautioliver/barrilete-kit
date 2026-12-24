---
skill: implement-issue
issue: 443
pr: 467
area: none
paths: scripts/agents/install-role-bot.sh, scripts/agents/test-install-*.sh, CHANGELOG.md
date: 2026-12-24
skill_sha: d21b799641037272b05a6b95c21401f400fc0b84
model: sonnet
role: implementer
agent_sha: 3932daaae59b9a9303a16bc4319047d24e25a323
---
**Deviations:** round 2 (merge of main plus a --help test): no red.sh commit for the new cases; they were shown failing by shortening each sed range by one line.
**Decisions not covered:** the --help test was added for all three installers, not only the role-bot one named in the task.
**What the review found:** /code-review (low) on the branch reported nothing.
