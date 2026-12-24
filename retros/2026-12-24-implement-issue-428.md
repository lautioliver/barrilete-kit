---
skill: implement-issue
issue: 428
pr: 466
area: none
paths: scripts/agents/install-role-bot.sh, scripts/agents/test-install-role-bot.sh, .claude/skills/implement-issue/SKILL.md
date: 2026-12-24
skill_sha: d21b799641037272b05a6b95c21401f400fc0b84
model: opus
role: session
---
**Deviations:** the first red was written before the approval of the sensitive path arrived (tests only); the installer was edited after it. `verify.py --help` runs the checks instead of printing help, so I ran the checks the map selects by hand, in parallel. `/security-review` was replaced by a review by hand: the change is fixed text.
**Decisions not covered:** what to do when an automatic notice says "decide it yourself" about something under "Must ask first": I did not take it as a yes and kept the installer untouched until the owner's approval was relayed.
**What the review found:** `/code-review` found that a worker continuing an open PR could stay on Orca's branch, that the step did not mention `--hotfix` or `--name`, and that the check named only one branch format (all fixed, with tests). It also found that room launches skip kit/ADR-011 D3 (left as a question in the PR).
**Proposal:** give `verify.py` a real `--help` and make it reject unknown arguments.
