# <PROJECT> documentation

TODO: what <PROJECT> is in one sentence, with a link to the ADR that defines it.

This folder is the map. The code is the truth of what runs; here it says **where to read** and **what not to mix**.

---

## How to read (pick a path)

| Who | Start here | Then |
|---|---|---|
| New person on the team | This file → [glossary](reference/glossary.md) → [journeys](reference/journeys.md) | [setup](development/setup.md) and get running |
| Product / business | [Vision](development/vision.md) → [Spec](../README.md) → [roadmap](development/roadmap.md) | [horizon](development/horizon.md) (it is not the next ticket) |
| Engineering (what exists today) | [architecture](development/architecture.md) → [modules](reference/modules.md) → [domain](reference/domain.md) | [surfaces](reference/surfaces.md) |
| Deploy | [deploy](development/deploy.md) | Infrastructure ADRs |
| Agent / LLM | [`llms.txt`](llms.txt) and [`AGENTS.md`](../AGENTS.md) | Do not invent schema or roadmap |

Rule: if a product document and the code do not match, [architecture.md](development/architecture.md) **wins**. The [README](../README.md) is spec (it includes what is coming). The [vision](development/vision.md) summarizes what it is, what exists and what is coming. The [horizon](development/horizon.md) is a long-term conversation.

---

## Layers of truth

| Layer | File | Used for |
|---|---|---|
| Spec | [`README.md`](../README.md) | What we want the product to be |
| Vision | [`development/vision.md`](development/vision.md) | What it is / what exists / what is coming (narrative) |
| Now | [`development/architecture.md`](development/architecture.md) | What is implemented |
| Order | [`development/roadmap.md`](development/roadmap.md) | What gets built and in what order |
| Later | [`development/horizon.md`](development/horizon.md) | Long-term ideas — **do not implement** |
| Why | [`decisions/`](decisions/) | ADRs |
| How it is run | [`development/setup.md`](development/setup.md) | Local dev |
| How it is published | [`development/deploy.md`](development/deploy.md) | Environments and deploy |
| How it is integrated | [`guides/`](guides/) | Third-party integrations |
| Map | [`reference/`](reference/) | Glossary, data, screens, modules, journeys |

---

## Index

### Reference

- [Glossary](reference/glossary.md) — words that do not change
- [Contexts](reference/contexts.md) — bounded contexts, their own terms and how they relate
- [Domain and data](reference/domain.md) — tables, IDs, states
- [Surfaces](reference/surfaces.md) — URLs and who gets in
- [Modules](reference/modules.md) — where each thing lives in the code
- [Journeys](reference/journeys.md) — end to end, with files

### Development

- [Setup](development/setup.md)
- [Implemented architecture](development/architecture.md)
- [Vision](development/vision.md)
- [Roadmap](development/roadmap.md)
- [Horizon](development/horizon.md)
- [Deploy](development/deploy.md)
- Audits: `development/audit-<topic>-<YYYY-MM-DD>.md`. Each finding with a stable ID (`AUD-01`…) so an issue can be opened per finding.

### Decisions

- [How to write an ADR](decisions/README.md)
<!-- template:start -->
- [ADR-001 (kit)](decisions/ADR-001-language-labels-and-names-in-english.md) — kit language: labels, names and prose in English, with a Spanish README (kit ADR: the init does not install it)
<!-- template:end -->
- [ADR-002](decisions/kit/ADR-002-structured-red-validation.md) — red tests are validated only with a structured report (JUnit XML)
- [ADR-003](decisions/kit/ADR-003-minimal-ddd-glossary-and-contexts.md) — every project gets a domain glossary and a bounded-context map, with the rules the agents apply to them
- [ADR-004](decisions/kit/ADR-004-orchestrate-launch-mode-per-role.md) — `/orchestrate` launches each role as a `bk` agent or a subagent, per `roles.yml` (accepted)
- [ADR-005](decisions/kit/ADR-005-tasks-and-events-for-bk-agents.md) — a `bk` agent works on a task with a state and an event log, and declares its close with `bk done` (accepted)
- [ADR-006](decisions/kit/ADR-006-rules-store-for-agents.md) — one rules store for the agents (`barrilete-rules`) that replaced the kit's lessons file and the `bk learn` lessons (accepted)
- [ADR-007](decisions/kit/ADR-007-per-project-learning.md) — learning data lives in each project's store (local by default), with one metadata-only event, proposals to the project first and per-cell measurement (rule × model × harness × role); replaces ADR-006 D1, D5, D6 and D10 (proposed)
- [ADR-008](decisions/kit/ADR-008-worktrees-per-epic-develop-and-test.md) — agents work in fixed worktrees inside `<repo>-wt/`: `develop/` for standalone issues and hotfixes, `<N>/` and `<N>-test/` per epic, `review-<pr>-<suffix>/`; the rest is loose (accepted)
- [ADR-009](decisions/kit/ADR-009-encargado-an-orca-bot-per-project.md) — the encargado: one Orca bot per project that, with the person's "yes", starts Orca workers in the kit's worktrees, with the kit's guardrails in its home (accepted)
- [ADR-010](decisions/kit/ADR-010-coordinador-above-the-encargados.md) — the coordinador: one Orca bot per project above the encargados of its repos; it consults and hands over, the person's «yes» can go through it quoted (proposed; amends ADR-009 D3)
- [ADR-011](decisions/kit/ADR-011-project-room-with-one-bot-per-role.md) — the project room: one Orca group room per project with one fixed bot per role (coordinador, encargado, implementer, reviewer); the person's «yes» is said in the room with @ (proposed; amends ADR-009 D3, D8, D11 and ADR-010 D2, D5)
- [ADR-012](decisions/kit/ADR-012-agent-memory-and-learning-on-orca.md) — agent memory and learning on Orca: no vault and no `bk learn`; rules reach the bots from the pinned `rules.lock`, a project's shared facts live in a repo, capture moves to the kit; with the person's answers: installers copy the rules to each bot's `SOUL.md`, memory in a private repo by PR, the reviewer emits findings and a weekly automation proposes, `worker-done.sh` emits `task_end` (proposed; amends ADR-006 D1, D4, D9, D11 and ADR-007 D1, D3 to D6)
- TODO: `- [ADR-001](decisions/ADR-001-....md) — one-line summary`

### Guides

- TODO: one guide per integration.

### Agents

- [`AGENTS.md`](../AGENTS.md) — short conventions for whoever touches the repo
- [`llms.txt`](llms.txt) — compact index for models
- [`github-naming-convention.md`](github-naming-convention.md) — branches, commits, PRs, issues and labels ([`.github/labels.yml`](../.github/labels.yml))
- [`agents-map.json`](agents-map.json) — which docs to review depending on what changes, sensitive paths and required docs
- [`agents/subagent-contract.md`](agents/subagent-contract.md) — rules and output format of the subagents in `.claude/agents/` (implementer, light implementer, reviewer)
- [`agents/bitacora.md`](agents/bitacora.md) — the project log (front page `docs/bitacora.html`, one page per month in `docs/bitacora/`), where ideas are thought through with drawings: what it is for, how `/bitacora <topic>` adds entries (`scripts/agents/bitacora_add.py`), its components and its design tokens
- [`agents/learning-event.md`](agents/learning-event.md) — the learning event v1, its validator and the store (`.barrilete/learning.json`, ADR-007)
- [`agents/classes.yml`](agents/classes.yml) — the finding classes `review-pr` tags with (generated by `scripts/agents/sync-rules` from barrilete-rules, ADR-006)
- Skills in [`../.claude/skills/`](../.claude/skills/): `plan-feature`, `create-issue`, `implement-issue`, `debug`, `db-migration`, `update-docs`, `review-pr`, `project-status`, `git-workflow`, `improve-skills`, `orchestrate`, `bitacora`, `encargado`, `coordinador`, `rotate-room-chat`
- The docs are validated in CI: [`../scripts/agents/check-docs.py`](../scripts/agents/check-docs.py)

---

## How to maintain this section

- Change in **behavior that already runs** → `architecture.md` and, if it applies, `reference/*`.
- Change in **product order** → `roadmap.md`.
- Change in the **narrative of what it is / what exists / what is coming** → `vision.md`.
- A **someday** idea → `horizon.md`, not the code.
- Irreversible decision → new ADR in `decisions/`.
- An ADR and the code do not match → update the ADR or the code; do not leave both.
- New document → add it to this index. It is added to `llms.txt` only once it has content (not just `TODO:`).

Do not duplicate canonical lists (endpoints, tables): they live in a single file and the rest link to it.
