---
skill: implement-issue
issue: 456
pr: 457
area: docs
paths: scripts/init-template.sh, scripts/install.py, scripts/update.py, scripts/grow.py, scripts/agents/check-docs.py, scripts/agents/agents_map.py, .claude/skills, docs, .claude/i18n
date: 2026-12-22
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: opus
role: session
---
**Deviations:** the local commits after the first red were amended before the first push, to fix mistakes in my own tests; each red was validated again on its final commit. The full suite ran just before the last amend; only the two suites it touched ran again at the head.
**Decisions not covered:** the init keeps recognizing `--lang` (without offering it) because the `update.py` and `grow.py` already installed look for that branch: without it a Spanish project would silently get English files. What to do with projects in Spanish is a question for the owner in the PR; meanwhile the update stops and changes nothing.
**What the review found:** `/code-review` gave 7 findings: 6 fixed, among them that check-docs no longer saw two agents with the same name, that labels.yml items in another format were lost, and that the update message could offer a version the project cannot go to. The seventh is a wording in docs.yml, left for the owner because it is CI. The suites found three of mine: a new assertion that reused a variable of test-update.sh and broke an older case, install.py calls outside the test-tap guard, and a README phrase that reached installed projects and pointed at a file they do not have.
**Proposal:** in kit-wide removals, look for who reads what is removed in the versions already installed (their update.py runs with the new template), not only in the tree.
