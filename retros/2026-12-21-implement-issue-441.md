---
skill: implement-issue
issue: 441
pr: 450
area: infra
paths: scripts/agents/sync-rules, scripts/agents/install-encargado.sh, scripts/agents/install-coordinador.sh, scripts/agents/test-install-*.sh, README.md
date: 2026-12-21
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: ec9905b0b2ccc515993377b8b1d066ccc4f130be
---
**Deviations:** none. The installers are a sensitive path (infra); I took ADR-012 D7 (decided by the person) as the approval and said so in the PR for the reviewer to confirm, instead of asking.
**Decisions not covered:** without `.barrilete/rules.lock` the installers write the section with no block and warn (not an error); exit 67 for unreadable rules; new `--rules-url` flag for tests/offline. All listed in the PR for the reviewer.
**What the review found:** `/code-review` medium: two nits, both fixed (dry-run printed `rules:begin` instead of `repo@sha`, with a red test; dry-run clones, now in the header). In the red, a `grep` on empty output inside a pipeline bailed out the script: use `sed -n '/re/p'` before a pipe.
**Proposal:** none.
