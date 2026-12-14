---
skill: implement-issue
issue: 391
pr: 396
area: docs
paths: docs/decisions/kit/ADR-009-*, docs/reference/glossary*, profiles/small/docs/glossary*, docs/README*, docs/llms*, CHANGELOG.md
date: 2026-12-14
skill_sha: 27d1c0d53ef7701cb3498a247d275fd65385fbbe
model: opus
role: session
---
**Deviations:** I recommended to the person a `template:` block in the glossary "that the init removes" without checking `init-template.sh`. The init only strips those blocks from a fixed list of files, and the glossary is not on it. I found it after writing the block, said so, and the person chose another option. I also started `test-init.sh` in the background and then changed files while it ran. I stopped it and ran it again on the final commit.
**Decisions not covered:** The epic's D5 ("rotation on its own") did not match what #390 found (Orca compacts in the same chat). I asked the person instead of adjusting it myself. The skill does not say how to treat an epic decision that the verification issue proves impossible.
**What the review found:** /code-review found 5 important issues in the ADR: the order of D8 and the undo when a launch fails, the cap of 3 that contradicts ADR-004 D5 (left as an open question), no worktree for the reviewer, the `ask`/`escalation` wake-up cited as verified when it was not, and the lock release of D10 that contradicts `implement-issue` after a handoff. It also found 3 nits: the glossary's context and small profile, the CHANGELOG, and a typo.
**Proposal:** In step 2, before proposing where a template-only text goes, check `init-template.sh` for which files it strips `template:` blocks from.
