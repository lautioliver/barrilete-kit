---
skill: implement-issue
issue: 417
pr: 418
area: docs
paths: .claude/skills/coordinador, .claude/skills/encargado, scripts/agents/install-coordinador.sh, docs/decisions/kit
date: 2026-12-17
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: sonnet
role: implementer
agent_sha: 9e657c205443d8ccb0b6fbc9fe0cdb56545cb402
---
**Deviations:** the red commit had ids built at run time (`($f)` in a loop), which `test-tap.sh` rejects; `red.sh` accepted it, I only saw it in `verify.py`. I rewrote the red commit before opening the PR. `verify.py` took more than 2 minutes in the foreground. The PR still has `business-logic` approval only through the orchestrator, not a comment of the person: said in the PR.
**Decisions not covered:** whether a coordinador's handoff counts as the «yes» (asked; the first ask got no answer, I picked "a handoff is not a yes", then the person chose to let the quoted «yes» pass through and I amended ADR-009 D3 and the encargado skill). How the CI treats docs in `--lang es`/`--small` projects: the skill's ES text cannot link a `.es.md` path, and a test that reads both languages has to skip when only one exists.
**What the review found:** the quoted «yes» cannot be verified by the encargado (documented in the ADR); repeated encargado across repos (fixed, test first); `git fetch` in a checkout contradicted "read only" (fixed); the "never launch" boundary is only skill text (said in ADR D2). Not fixed: staging folder inside `skills/` (same as the encargado installer). Two CI failures after the PR: ADR path of a deleted script in `--small` and a language-dependent test; plus one flaky timing test in test-labels-check (rerun passed).
**Proposal:** `implement-issue` could say to run `bash scripts/agents/test-tap.sh` and `scripts/test-init.sh` (or `verify.py`) before the PR when adding a new `test-*.sh` or a doc that names a kit script path: the CI `docs` job takes 15 minutes and these two failed only there.
