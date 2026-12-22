---
skill: implement-issue
issue: 456
pr: 457
area: docs
paths: scripts/update.py, scripts/grow.py, scripts/init-template.sh, scripts/test-update.sh, scripts/agents/test-i18n.sh, AGENTS.md, .github/workflows/docs.yml
date: 2026-12-22
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: opus
role: session
---
**Deviations:** second round of the PR, in an Orca worktree (`kelp`) outside `<repo>-wt/`, so no `prepare.sh` and no lock. The commit in barrilete-rules has no issue of its own there: its PR refers to #456 of the kit.
**Decisions not covered:** the `update.py` that a project already has passes `--lang es` to the new init, so changing only the new `update.py` would have left every real project stopped. The init lets it through when `AGENT_KIT_DATE` is set. The installed `grow.py` cannot be told apart from a person, so it still stops and says to run `update.py` first.
**What the review found:** `/code-review` found nothing. The green run found two cases of mine that failed in the red for a wrong reason (a heading that does not exist, a grep that matched the CHANGELOG printed by `update.py`): `red.sh` had accepted them.
**Proposal:** (1) After the green, compare the ids that failed in the red with the ones that pass now: a case that fails in both proves nothing. (2) `test-init.sh` goes over the 1800 s limit of `red.sh` on a loaded machine: put the red of new init cases in a short suite, or split `test-init.sh`. (3) Keep the logs of parallel suites outside the checkout: the suites copy untracked files, and on macOS `g2` and `G2` are the same folder.
