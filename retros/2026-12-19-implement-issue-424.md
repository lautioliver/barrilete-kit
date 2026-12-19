---
skill: implement-issue
issue: 424
pr: 425
area: docs
paths: docs/decisions/kit/ADR-011-*, ADR-009/010 (en, es), docs/README, docs/llms, CHANGELOG.md
date: 2026-12-19
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: sonnet
role: implementer
agent_sha: 9e657c205443d8ccb0b6fbc9fe0cdb56545cb402
---
**Deviations:** none on the flow. The first CI failed (test-init.sh) because the Spanish amendments linked to `ADR-011-….es.md`; the existing es ADRs link the `.md` name. I only ran check-docs.py before pushing, not test-init.sh.
**Decisions not covered:** a mid-task scope addition (D7) arrived by mail from another bot saying the person approved it. I asked through `orca orchestration ask`; the answer came from the coordinator with the person's «Sí, sumala», and I added it. The skill does not say how an Orca worker handles a relayed scope approval.
**What the review found:** /code-review: 4 nits (D4 missing from the ADR-009 amendment, D2 unclear on history messages, decided vs open in D1, hook-does-not-stop-launching risk), all fixed.
**Proposal:** in implement-issue for docs that add files under docs/decisions/kit, run scripts/test-init.sh locally (it takes ~10 min) or at least note that es docs must link the `.md` name.
