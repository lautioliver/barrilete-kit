---
skill: implement-issue
issue: 433
pr: 465
area: infra
paths: scripts/agents/learning_ab.py, scripts/agents/learning.py, scripts/agents/test-learning-ab.sh, docs/agents/learning-event.md
date: 2026-12-23
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: 3932daaae59b9a9303a16bc4319047d24e25a323
---
**Deviations:** /code-review was not run again on the fixes it asked for or on the later CI fix. The HTML of the issue was written before the final CI run.
**Decisions not covered:** five points asked before coding (field name, worktree kind, judge, stage rules, records); four more came out of /code-review and are listed in the PR for the reviewer.
**What the review found:** an unfinished run could be judged and its worktree deleted; the rule's check message reached the arm without the rule; the reader's environment was stamped on the runs; rebase-merged PRs gave a base with the solution in it; a check that cannot verify was accepted as detector. CI found that the new test failed in a --small project (no verify.py).
**Proposal:** a new test-*.sh that copies kit scripts should be run through scripts/test-init.sh before the first push: verify.py did not select it for this change.
