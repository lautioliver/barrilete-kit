---
skill: implement-issue
issue: 469
pr: 470
area: infra
paths: scripts/agents/memory-index, scripts/agents/install-*.sh, scripts/agents/test-install-*.sh, docs/agents-map.json, ADR-012
date: 2026-12-25
skill_sha: d21b799641037272b05a6b95c21401f400fc0b84
model: sonnet
role: implementer
agent_sha: 3932daaae59b9a9303a16bc4319047d24e25a323
---
**Deviations:** a second nit of /code-review (traceback on a filesystem error while copying) was left unfixed and explained in the PR: a red for it would need tap_run expecting status 1, which the red rules forbid. The last ADR sentence went in without a new verify.py run before the push; verify.py was run again after opening the PR.
**Decisions not covered:** how to make the project-only copy (plain files without .git instead of the partial clone the issue suggested); what "line of the index" means (fact lines only); that changing an existing test line in the red needs a new case id, or red.sh rejects it.
**What the review found:** two nits: the block size depends on the bot's home path (documented in the ADR); a traceback with exit 1 on a copy error in a direct run (not fixed). Outside the review: the PR title and Labels workflows end in startup_failure on this PR and on earlier branches, so CI does not check titles or labels today.
**Proposal:** the skill could say what to do when a required-looking workflow ends in startup_failure on every PR.
