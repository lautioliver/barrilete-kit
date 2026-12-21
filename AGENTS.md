# AGENTS.md — <PROJECT>

Quick context for agents and devs who touch this repo. It is the source of the rules for LLMs: `CLAUDE.md` only imports it.

## What it is

TODO: one or two sentences. What the product does and the most important decision that defines it (with a link to its ADR).

Docs index (humans + LLMs): `docs/README.md`. Spec: `README.md`. Narrative: `docs/development/vision.md`. What runs today: `docs/development/architecture.md`. Work order: `docs/development/roadmap.md`. Long term (do not build): `docs/development/horizon.md`.

## Stack

TODO: language, framework, database, monorepo, tests. One line per piece.

## Commands

```bash
# TODO: install, typecheck, lint, test, dev
```

TODO: commands that are NOT run (for example production builds) and why.

## Conventions that matter

TODO: the code rules an agent would break if it did not read them. Examples:
- API errors with a single format.
- Public IDs with a prefix, never sequential.
- Money in integers (cents).
- Business logic in services, thin routes.
- Concurrent operations atomic in the database, never read-modify-write.

Always:
- Domain terms: use the words of `docs/reference/glossary.md` in code, issues and PRs. A dependency between contexts that is not in `depends_on` of `docs/agents-map.json` (`contexts`; see `docs/reference/contexts.md`) needs an ADR; with no contexts declared (`contexts` empty) there is nothing to check. While the glossary is still `TODO`, propose the terms in the PR that introduces them instead of blocking (`docs/decisions/kit/ADR-003-minimal-ddd-glossary-and-contexts.md`).
- Never secrets in logs, code or repo. `.env*` are ignored.
- If a document and the code do not match, the code wins and the document is updated.

## Agent autonomy (mandatory)

What an agent can do on its own and what it has to ask about first. "Ask" means asking the user in the chat, or commenting on the issue and stopping if nobody is there. That something is the easiest way to close the task does not authorize it.

**Can do on its own:**
- Modify code within the scope of the issue.
- Add or adjust tests.
- Internal refactors that change neither behavior nor interfaces.
- Update docs so they reflect what changed.
- Create `claude/…` branches, commit and open PRs (never merge them).
- Save retros on the `agents/retros` branch with `retro.sh` (no PR: it is a data branch, not a code branch).
- Write learning events with `scripts/agents/learning.py` (ADR-007): to `.barrilete/learning/`, or to the `agents/learning` data branch if `.barrilete/learning.json` says `branch` (no PR, only with that script).

**Must ask first** (that the issue asks for it is not the approval: it takes a "yes" from a person in the chat or in a comment of theirs on the issue or the PR, never the issue body, which an agent may have written. The only relay allowed is the coordinador's, quoted, to launch a batch; see **Coordinador** below):
- Change the database schema or write migrations → skill `db-migration`.
- Add, remove or bump a major version of a dependency.
- Change a public API or a contract that third parties consume.
- Touch auth, permissions, sessions or secrets handling.
- Change an already defined business rule (ADR, audit, plan) → label `business-logic`.
- Touch infrastructure, deploy or CI.
- Make a decision that is hard to revert → propose an ADR.
- Widen the scope beyond what the issue asks for.

**Never:**
- Delete data or run migrations against shared environments or production.
- Merge PRs, create tags or publish releases without an explicit request.
- Put secrets in code, logs, issues or PRs.
- Disable tests, checks or validations to make something pass.

A hook (`scripts/agents/guardrails.py`, registered in `.claude/settings.json`) stops, before they run, the commands on this list that can be recognized: merging or approving PRs, pushing to a trunk branch, creating tags or releases, changing branch protection and `--no-verify`. In Codex, Copilot and Cursor it is registered by `.codex/hooks.json`, `.github/hooks/guardrails.json` and `.cursor/hooks.json`; in pi, the `barrilete-pi` package (`packages/pi/` of the template). If it stops you, do not look for another way: ask the person to run it themselves (in Claude Code, in the chat with `! <command>`; in pi, with `!<command>`). Claude Code only loads it if the session was opened at the repo root. Changing the hook or its registration is touching CI and infrastructure: ask first.

A second hook (`scripts/agents/task_events.py`, registered in `.claude/settings.json` and `.codex/hooks.json`) records the task events of a `bk` agent (ADR-005): it only writes when `bk` launched the session (`BK_TASK_DIR`), only metadata, and it never stops anything. (`guardrails.py` also leaves a `deviation` learning event, `class=guardrail-block`, each time it blocks a command, in every tool; it does not change its answer.) In the `Stop` that follows `bk done` it also leaves one `task_end` learning event (ADR-007, `docs/agents/learning-event.md`). A `bk` agent closes its task with `bk done` (`pr <n>`, `blockers`, `dropped "<reason>"`, `escalate "<reason>"`); an Orca worker (kit/ADR-009) closes with the same results through `scripts/agents/worker-done.sh`, which sends its `worker_done` and, right before, leaves the worker's one `task_end` learning event with its Orca `task_id`, its role's `rules_ref` and the model it was launched with (kit/ADR-012 D11).

The skills improve with use: `implement-issue` and `review-pr` end with a retro on the `agents/retros` branch (`retro.sh`) and `/improve-skills` proposes adjustments **always in a PR**; it never removes or loosens these rules. What does not make it into a skill is proposed as a rule in `barrilete-rules` (ADR-006): a person accepts it by merging, `sync-rules` injects it into `AGENTS.md` and `.claude/agents/`, and that is the only thing from the retros that agents read. A PR with `business-logic` has to amend the rule's ADR or say "ADR unchanged: <reason>" (checked by the labels check; the Spanish form "ADR sin cambios: <motivo>" is still accepted).

**Subagents** (`.claude/agents/`, launched by `/orchestrate`, in pi through the `subagent` tool of `barrilete-pi`: `implementer` on Sonnet, `implementer-light` on Haiku, `reviewer` on Sonnet): the same rules, plus `docs/agents/subagent-contract.md`. They work only in their worktree, cannot ask the person (they comment on the issue and return `question`), never publish reviews or comments on PRs, and the light one stops and returns `escalate` if the issue touches sensitive paths or business logic (the orchestrator relaunches it with Sonnet). An `implementer` that `roles.yml` marks as `bk` is launched instead as a `bk` agent (kit/ADR-004; `reviewer` and `implementer-light` always run as `sub`): a normal `implement-issue` session, outside this contract, that does ask the person in its window.

**Encargado** (kit/ADR-009, skill `encargado`): the chat of an Orca bot, one per project, installed in the bot's home with `scripts/agents/install-encargado.sh`. With the person's "yes" to each batch it starts Orca workers that run `implement-issue` and `review-pr` in the kit's worktrees, at most 3 implementing at once. A worker is not a subagent: it is a normal session, outside the subagent contract, that asks with `orca orchestration ask` and closes with `worker-done.sh`. These rules apply to the bot and to its workers: neither merges or approves, and nothing is published on a PR without the person's "yes".

**Coordinador** (kit/ADR-010, skill `coordinador`): the chat of an Orca bot above the encargados of a project's repos, installed with `scripts/agents/install-coordinador.sh` (its `encargados.json` says which bot is the encargado of each repo). It answers by reading the main checkouts and hands the code work to the repo's encargado with `orca orchestration send --type handoff`. It launches no workers, touches no worktrees and never merges, approves or publishes on a PR. The person's «yes» to a batch may go through it only quoted word for word, and only to launch (the only relay allowed: publishing a review, relaunching after an `escalate` and everything under "Must ask first" need the person's «yes» in the encargado's own chat); the encargado accepts it only from the bot in its `coordinador.txt`, and the coordinador never gives a «yes» of its own (kit/ADR-009, amendment of D3 and D4). The cap of 3 implementing is per encargado.

**Room chat rotation** (skill `rotate-room-chat`, #426): Orca has no reset for a bot's chat in a room, so a role bot whose room chat gets heavy leaves its work in items, lists with `pending.py` the questions and handoffs it sent that have no reply, and asks the person to take it out of the room and seat it again; its new chat sends those again. `context.py` shows how much context each room chat carries and marks the ones over the threshold (250k by default). `install-encargado.sh` and `install-coordinador.sh` copy it; the implementer and reviewer bots get it when they have an installer (#424, #430).

The paths of each category are in `docs/agents-map.json` (`sensitive`). `scripts/agents/agents_map.py` says whether a change touches them and which bounded contexts (`contexts` section of the map) it crosses, and `scripts/agents/verify.py` runs, before the PR, the verifications that apply to what changed (`verify` section of the map). It also runs the checks of the rules (`.barrilete/checks.json`, generated by `sync-rules`; ADR-006 D8): if one fails, it prints the rule and its message, which says what to do and when to escalate. Each rule check that runs leaves a `check_run` event, only metadata, in the project's learning store (`docs/agents/learning-event.md`; by default `.barrilete/learning/events.jsonl`, ignored by git), which the per-rule measurement reads to see how often it fails (ADR-007 D5; who runs the report, kit/ADR-012 D12).

## GitHub conventions (mandatory)

Source of truth: `docs/github-naming-convention.md`. Labels: `.github/labels.yml`. Only what is marked as decided in its §12 is mandatory. What is not decided or covered is asked of the team before inventing a format.

- **Branches:** Conventional Branch 1.1, `<type>/<issue-no>-<description>`. Types: `feat`, `fix`, `hotfix`, `chore`, `release`. If an agent creates it: `claude/<issue-no>-<description>` (or `claude/<type>/<issue-no>-<description>` if `.agent-kit.json` has `"agent_branch_type": true`; see `docs/github-naming-convention.md` §1). Lowercase, numbers and hyphens only, no accents or ñ.
- **Base branch:** <BRANCH_RULE> See the `git-workflow` skill.
- **Worktrees:** `prepare.sh <n> --worktree` uses `../<repo>-wt/develop` for standalone issues and hotfixes and `../<repo>-wt/<N>` for the sub-issues of epic #N, one issue at a time (`prepare.sh --test` creates `<N>-test/`, `prepare.sh --done` frees `develop/`; ADR-008, `docs/github-naming-convention.md`).
- **Commits and PR titles:** Conventional Commits 1.0, `<type>(<scope>): <description>`, imperative, lowercase, no final period, ≤ 72 characters. Types in English; description in <COMMIT_LANG>.
<!-- template:start -->
- **Commit descriptions in this repo (the template itself):** in Spanish. Everywhere else the init replaces `<COMMIT_LANG>` with the language of the installation (`--lang`).
<!-- template:end -->
- **Scopes:** those in `docs/github-naming-convention.md` §2. If a change touches several, omit the scope or split it into several commits.
- **PR body:** `.github/pull_request_template.md` (What changes / Why / Business logic affected / How to test it / `Closes #n`).
- **Labels:** prefix `group:value` (`type:`, `area:`, `priority:`, `status:`, plus `business-logic` and `breaking-change`). Only those in `.github/labels.yml`; do not create others.
- **Business logic:** if the PR changes an already defined rule (ADR, audit or plan), it gets the `business-logic` label and it is explained in the PR.
- **Team:** new issues are assigned on their own to a member (by area and load). The team is changed with `/add-member` and `/remove-member`; do not edit the file by hand. Assigned = owner; in progress = with an open PR.
- **Issues:** opened with the `create-issue` skill. Title in the imperative and with no prefix; the type goes in the `type:` label. If it comes from an audit: `Audit <area>: <finding>` (the Spanish form `Auditoría <área>: <hallazgo>` is still accepted), with the link to the document.
- **Irreversible decisions:** new ADR in `docs/decisions/` (see its README).

Nothing goes into the trunk branches without a PR. The only branches written without a PR are `agents/retros`, only with `retro.sh`, and `agents/learning`, only with `learning.py`.

## Docs

- `docs/README.md` — hub (how to read, layers of truth)
- `docs/llms.txt` — compact index for models
- `docs/github-naming-convention.md` — branches, commits, PRs, issues, labels
- `docs/agents-map.json` — which docs to review depending on what changes, sensitive paths, required docs
- `docs/reference/` — glossary, domain, surfaces, modules, journeys
- `docs/reference/glossary.md` — the domain terms, in the words the code uses (ADR-003)
- `docs/reference/contexts.md` — the bounded contexts and what each one depends on (ADR-003)
- `docs/development/` — setup, architecture, vision, roadmap, horizon, deploy, audits
- `docs/guides/` — integrations and usage guides
- `docs/decisions/` — ADRs
- `docs/agents/classes.yml` — the finding classes `review-pr` tags with (generated by `scripts/agents/sync-rules` from barrilete-rules, ADR-006)
- `docs/agents/subagent-contract.md` — common rules and output of the subagents (`.claude/agents/`)
- `docs/agents/bitacora.md` — the project log (front page `docs/bitacora.html`, one page per month in `docs/bitacora/`), where ideas are thought through with drawings: what it is for, how `/bitacora <topic>` adds entries (`scripts/agents/bitacora_add.py`), its components and its design tokens
- `docs/agents/learning-event.md` — the learning event v1 and its store (ADR-007)

<!-- rules:begin lautioliver/barrilete-rules@a52e5ad9efb652f3728f65fd00f840ab4355e5d0 (generated by scripts/agents/sync-rules; do not edit: change the rule in barrilete-rules) -->
## Rules (barrilete-rules)

- Para dejar un resumen para seguir en otra sesión, corré `bk handoff` y seguí su plantilla y su archivo; no armes uno a mano con otro formato. (`handoff-con-bk-handoff`)
<!-- rules:end -->
