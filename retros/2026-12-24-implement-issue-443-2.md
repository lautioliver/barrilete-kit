---
skill: implement-issue
issue: 443
pr: 467
area: infra
paths: scripts/agents/memory-index, scripts/agents/install-*.sh, scripts/agents/test-install-*.sh
date: 2026-12-24
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: 3932daaae59b9a9303a16bc4319047d24e25a323
---
**Deviations:**
- A new test ran `init-template.sh` by its path without `cd` into the copy: the init works on the repo of the current directory, so `red.sh` rewrote 862 files of the worktree. All tracked and everything committed, so `git restore` recovered it; main checkout untouched. The "isolate what touches the real system before breaking things" lesson applied and I did not follow it.
- Added a `falla()` helper to a test, which `test-tap.sh` forbids; only the full `verify.py` caught it.
- Ran `verify.py --help`, which does not exist and starts a real run.
- The red for the init case had to move from `test-init.sh` into the installer test (touching `test-init.sh` makes the red run every copied test inside it).
**Decisions not covered:** the lock format and the index line were approved by the person; no size limit on the index, left as a question in the PR.
**What the review found:** map paths that `init` deletes without `?`; `memory-repo/` with local work deleted on reinstall; temporary clone left behind on interrupt; no size limit on the index (not changed).
**Proposal:** `init-template.sh` could refuse to run when the current directory is not the repo the script lives in. `test-install-coordinador.sh` has two `tap_done` lines, so anything appended between them never runs.
