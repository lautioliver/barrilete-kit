# Learning event (v1)

What a project records to measure whether its rules work (ADR-007 D5). The decisions are in [ADR-007](../decisions/kit/ADR-007-per-project-learning.md); this page is how the kit carries them out. The code is `scripts/agents/learning.py`.

## Where it goes

`.barrilete/learning.json` of the main checkout chooses the store (ADR-007 D2), also from a worktree: an old copy in a worktree does not open a second store. `init`, `install` and `update` bring it with `local`:

```json
{"store": "local"}
```

| store | where | leaves the machine |
|---|---|---|
| `local` (also without the file) | `.barrilete/learning/events.jsonl` of the main checkout, also from a worktree. The folder carries its own `.gitignore` and the root `.gitignore` ignores it too. | no |
| `branch` | the data branch `agents/learning`: each write is one plumbing commit on the local branch, without touching the working branch, the index or the tree. `learning.py push` uploads it and joins the lines if the remote moved. | only with `push` |

`agents/learning` is written without a PR and only with `learning.py`, like `agents/retros` with `retro.sh`. In a public repo its data is public.

## The event

One JSON line per event, only with the fields of the ADR-007 D3 table. Required: `v`, `ts`, `project`, `kind`, `model` and `harness`.

| field | form |
|---|---|
| `v` | `1` |
| `ts` | `YYYY-MM-DDTHH:MM:SS[.ffffff]Z` (UTC) |
| `project` | the repo name (of `origin`, or else the folder of the main checkout; what is not a letter, number, `.`, `_` or `-` becomes `-`) |
| `task_id` | the ADR-005 id (`244-implementer`) or an Orca task id (`task_36acabee2e54`) |
| `pr` | a positive number |
| `provider`, `harness`, `area`, `role`, `class`, `rule_id`, `outcome` | slug: lowercase, numbers and hyphens |
| `model` | a model id without spaces (`claude-sonnet-5-5`, `openai/gpt-4o`) |
| `kind` | `check_run`, `task_end`, `deviation`, `finding`, `review`, `ab_run` or `ab_test` |
| `arm` | `with` or `without`; only in `ab_run` |
| `tokens_in`, `tokens_out` | numbers from 0; only in `ab_run` |
| `evidence_ref` | a local path (`[A-Za-z0-9._~/-]`, up to 300), or only one of these URLs of `https://github.com/<owner>/<repo>/`: `pull/<n>` or `issues/<n>` (optional `#issuecomment-<n>` or `#discussion_r<n>`), `blob/<sha>/<path>` (optional `#L<n>` or `#L<n>-L<m>`; the path in that class, no `..`, up to 300) and `commit/<sha>`. `<sha>` is 7 to 40 lowercase hex digits; `<owner>` is up to 39 letters, numbers or `-`, not starting with `-`; `<repo>` is up to 100 of `[A-Za-z0-9._-]`, never only dots. Any other URL is rejected: `push` publishes the store, and a webhook or a token travels in the others (ADR-007 D3). Never the evidence itself |
| `rules_ref` | `<12 hex>.<12 hex>` (below) |

- `class`: in `finding`, an id from `classes.yml`; in `deviation`, the deviation type as a slug (`guardrail-block`, `user-correction`…), which D5 connects to a class through the `deviations` list of `classes.yml` (ADR-007 D3 and D5). The validator only checks that it is a slug.
- `outcome`: `pass`, `fail` or `skipped` in `check_run`; `completed`, `failed`, `incomplete` or `cancelled` in `task_end`; `pass` or `fail` in `ab_run`; `signal` or `no-signal` in `ab_test`; it does not go in `deviation`, `finding` or `review`.
- A field that is not in the table, or one with free text, makes the event invalid and nothing is written. The error names the field, never its value.
- `model` comes from `BK_MODEL` (or, without it, from `BARRILETE_MODEL`, which `bk` exports, or, without either, from the file `barrilete-model` in the git dir of the worktree where it runs, which an Orca worker writes as its first step: no variable reaches its hooks or its later shells, kit/ADR-012 D11); `harness` from `BK_HARNESS` (or, if it is unset or empty, `claude-code` with `CLAUDECODE=1`; a non-empty invalid one is `unknown`); `provider` from `BK_PROVIDER` (or `BARRILETE_PROVIDER`). Without a known model or harness the event says `unknown`: the emitter never guesses.
- The v0 lines of #323 (the `check_run` of `verify.py` before v1, with `check` and `branch`) are not migrated: `validate` counts them apart as legacy and does not mark them broken, as long as they have exactly that shape. Their `branch` has the characters of a branch name (letters, `ñ` included, numbers, `.`, `_`, `/`, `@`, `+`, `#` and `-`, without `..`), as v0 wrote it; their `task_id`, the ADR-005 one.
- With `BK_TASK_DIR` (a `bk` agent, ADR-005) it also carries `task_id`, `role` and `pr` when `task.json` has them, and `rules_ref`. An Orca worker has no `task.json`: its `task_end` carries the Orca `task_id`, its `role` and the `rules_ref` of that role (`learning.py emit task_end task_id=… role=…` computes it; it is never given by hand), and `emit` accepts `task_id` only in that event.
- Without `BK_TASK_DIR`, any other event takes the Orca `task_id` from the first line of the file `barrilete-task-id` in the git dir of the worktree where it runs (kit/ADR-012 D11), which an implementer worker writes after its model (the `encargado` skill) and `worker-done.sh` removes when the task closes; a `task_end`'s own `task_id` wins over it, and anything that is not an Orca task id is ignored. Only the `task_id`: no `role`, `pr` or `rules_ref`. A worker that ends without `worker-done.sh` leaves the file, and later events of that worktree carry its id until another worker overwrites it.

### rules_ref

`<first 12 of the rules.lock SHA>.<first 12 of the sha256 of the generated sections>`: the rules block of `AGENTS.md` and the one of `.claude/agents/<role>.md`. If `sync-rules` was not run again, the second half changes and the measurement knows which version the agent had. Without `rules.lock` it does not go.

## Who writes

| kind | who | when |
|---|---|---|
| `check_run` | `verify.py` | each rule check of `.barrilete/checks.json` that runs |
| `task_end` | `task_events.py` | the `Stop` after `bk done`, once `task.json` is terminal; one per task |
| `task_end` (Orca worker) | `worker-done.sh` (`--role`, `--model`) | right before its `worker_done`, with `completed` (`pr`, `blockers`; `pr <n>` also carries the `pr`, which is how the report joins the PR's findings and reviews to the implementer's model, harness and role) or `failed` (`dropped`, `escalate`); one per task (kit/ADR-012 D11) |
| `deviation` (`class=guardrail-block`) | `guardrails.py` | each command it blocks, in Claude Code, Codex, Copilot, Cursor and pi; the hook registration of each tool sets `BK_HARNESS` (`codex`, `copilot`, `cursor`; pi from `guardrails.ts`) when it is unset. It goes to the store of the repo of the session's working directory (the `cwd` the hook gets, not a `cd` inside the command); outside any repo (the home of an Orca bot, kit/ADR-009 D9), to the one of the checkout that `guardrails.py` belongs to. It never changes what the hook answers: if the event cannot be written, it blocks all the same |
| `finding` | whoever publishes a review: the encargado after the person's «yes», the room reviewer bot or a `review-pr` session (kit/ADR-012 D10, amended), with `learning.py emit-findings <pr> <review file>` | right after `gh pr review` succeeds; one event per `[class]` line of the review, with only `class` and `pr`; none if the review has no tagged findings or is not published |
| `review` | the same command, in the same call | one per published review, with only `pr`, with or without tagged findings: it is the round the per-cell report counts (kit/ADR-012 D12). It is written first; with an invalid tag nothing is written |
| `ab_run` | `learning.py ab read` (A/B of a rule, below) | one per run: `rule_id`, `arm`, the task's `pr`, the run's Orca `task_id`, `outcome` and, if its transcript is found, `tokens_in` and `tokens_out`; `model` and `harness` are the run's |
| `ab_test` | the same command | one per test that concludes: `rule_id` and `outcome` |
| `deviation` (the rest) | nobody for now: the transcript deviations are dropped until a rule needs them (kit/ADR-012 D11) | — |

Writing never stops the work: if the event cannot be written, `verify.py` and the hook go on.

## Commands

```bash
python3 scripts/agents/learning.py validate .barrilete/learning/events.jsonl   # 3 and the line of each broken event; counts legacy v0 lines apart
python3 scripts/agents/learning.py emit check_run rule_id=pr-metadata outcome=pass   # only ts, pr, area, role, class, rule_id, outcome and evidence_ref (inside a bk task not role or pr, which come from task.json); 64 with any other
python3 scripts/agents/learning.py emit-findings 12 review.md                  # one review, plus one finding per [class] line of a published review; 64 and nothing written with a class not in classes.yml
python3 scripts/agents/learning.py report [--html <file>] [--by role]          # the effect of each rule per cell (below)
python3 scripts/agents/learning.py propose [--out <dir>]                        # a draft rule (status: proposed) per class that repeats; the silent-stream alert (below)
python3 scripts/agents/learning.py ab spec <rule-id> <pr1> <pr2> <pr3>        # the A/B of a rule (below); also ab read and ab discard
python3 scripts/agents/learning.py push                                        # store branch only; 1 if git rejects it (with git's reason), 3 with an invalid learning.json
python3 scripts/agents/learning.py rules-ref implementer
```

## Report

`learning.py propose [--out <dir>]` (kit/ADR-012 D10, #431; `learning_propose.py`) reads the same store and drafts a rule for each class that repeats: events from 3 or more distinct units in the last 14 days, where a unit is the event's `pr` or, for an event with no `pr`, its `task_id` as if that task were a PR (an event with neither does not count), and a `finding` names its class and a `deviation` counts for the class its type maps to in the `deviations` lists of `classes.yml`. `other` never repeats. The `finding` and `deviation` events of an A/B run (below; its `task_id` is in an `ab_run`) do not count: they are experiments. Each draft is a file `<class>-observed.md` with `status: proposed`, the class in `classes`, and as evidence only the day, the kind, the deviation type and the PR (or the task) of each event. The draft is printed on stdout, or written into `--out <dir>` when the caller gives one (the weekly automation writes it in its own worktree). The command writes nothing into the checkout and no event. A rule that `.barrilete/rules/` already has is reported as `already there` and not drafted, and a draft already in `--out` is never overwritten. The PR that adds the file is opened by the weekly automation (ADR-012 D10), and the person accepts it by merging it with `status: accepted`. The draft defaults to `applies_to: implementer` and `scope: "*"`: the person adjusts both when merging it (that default is the draft's, not a rule of the store). The same command says so when the project has commits in the last 3 days and no event in that span (the silent-stream alert).

`learning.py report` (kit/ADR-012 D12, ADR-007 D5; `learning_report.py`) shows, per rule the project applies and per cell, whether the rule moved anything. It reads only the store, `.barrilete/rules.lock` (it clones `barrilete-rules` at that SHA, as `sync-rules` does, for the `classes`, `check` and `accepted` date of each rule) and `.barrilete/rules/`, and writes nothing in the store. `--url` changes the clone's URL; `--html <file>` also writes a page; `--by role` adds the implementer's role to the cell.

- **A/B runs:** a `check_run` whose `task_id` is in an `ab_run` does not count: it is a run of an experiment, not of the project's work. `propose` leaves out its `finding` and `deviation` events too.
- **Cell:** rule × model × harness (× role) of the **implementer of the PR**: the earliest `task_end` with that `pr`. The `finding` and `review` events are joined to it by `pr`, so the reviewer's own model does not matter. A PR with no such `task_end`, or whose model is `unknown`, counts towards no cell.
- **Round:** one `review` event (one published review). A PR reviewed twice is two rounds.
- **Before / after:** the day of the event against the `accepted` date of the rule (the same day is after). Only `accepted` rules that apply to the project; one with no `accepted` date is listed apart.
- **Per cell:** findings of the rule's `classes` per round, before and after, and the failure rate of its check (`skipped` does not count). The check runs are cut by model and harness, those of the event itself.
- **Deviations** (ADR-007 D5, #434): the `deviation` events whose type the `deviations` list of `classes.yml` maps to one of the rule's `classes`, per implementer task, apart from the findings per round. The deviation joins its task by `task_id` (the one of an implementer's `task_end` with a `pr`; each one is a task, and a PR can have several) and counts on the task's day, before or after `accepted`; the column is deviations per task, with the tasks in parentheses. A cell with fewer than 20 tasks (before and after together) says `small sample`. The verdict does not use it. A type that no class maps is not measured and the report lists it; a deviation with no `task_id`, like the ones of an Orca worker that did not write `barrilete-task-id`, joins no task and the report counts how many.
- **Verdict:** under 20 rounds (before and after together), `small sample` and no verdict. With 20 or more: `no baseline` if there are no rounds before or after, `improves` if findings per round dropped 10% or more, `no effect` if not.

## A/B of a rule

`learning.py ab` (#433, kit/ADR-012 D12; `learning_ab.py`) separates a rule's effect from a model change: it solves tasks the project already solved, with and without the rule, on the same model (Sonnet). The command launches nothing. It writes one worktree and one spec per run, the encargado (or the person) starts one Orca worker per spec, and the command reads the results. The `encargado` skill does not do it yet.

```bash
python3 scripts/agents/learning.py ab spec <rule-id> <pr1> <pr2> <pr3> [--judge <command>]   # stage 1: 2 runs, pr1
python3 scripts/agents/learning.py ab read <rule-id>                                         # judges, records, removes the worktrees
python3 scripts/agents/learning.py ab spec <rule-id> <pr1> <pr2> <pr3> --stage 2             # only after an ambiguous stage 1: 4 runs
python3 scripts/agents/learning.py ab discard <rule-id>                                      # removes the worktrees, records nothing
```

- **Tasks:** three merged PRs, each with the issue it closes, picked by the person where the deviation that originated the rule happened. The first is the one of the rule's `origin_ref` when it has it: an optional frontmatter field, a PR number or a commit sha (`origin` is another field, ADR-006 D3).
- **Worktrees:** `<repo>-wt/ab-<rule>-<pr>-<with|without>/`, a detached HEAD on the parent of the PR's merge plus one setup commit that takes the rule out of `AGENTS.md`, `.claude/agents/` and `.barrilete/checks.json` (both arms: the check judges the run, it is not a hint) and puts its text back in `AGENTS.md` (the `with` arm). A base whose `learning.py` predates `barrilete-task-id` gets the current one in that commit, so its events can be left out of the report. With "rebase and merge" the base is the commit before the PR's first one. No branch is created or moved.
- **Finished:** the worker leaves `barrilete-ab-done` in the worktree's git dir before its `worker_done`; `ab read` judges nothing while a run lacks it, its task id or a commit of its changes.
- **Success** of a run: it committed something, `verify.py` of the worktree is green and the deviation does not repeat. It repeats when the rule's check fails, when the store has a `deviation` with the run's `task_id` and a type that `classes.yml` maps to one of the rule's classes, or when `--judge` exits non-zero (run in the worktree, with `AB_BASE` = the run's base commit). A rule with none of the three is refused; so is one whose only detector is a check that cannot verify in a run's worktree (`pr-metadata` needs an open PR), at `ab spec`.
- **Stages:** stage 1 is one task, two runs. If the arms differ, the test ends: `signal` if the `with` arm succeeded, `no-signal` if the rule broke something (it failed and the `without` arm passed). If they are equal it is ambiguous, and stage 2 runs the other two tasks: `signal` when the `with` arm succeeded on more of the three tasks than the `without` arm.
- **Reading:** `signal` is not a verdict. Keeping a rule still needs the 20 rounds of ADR-007 D5.
- **Tokens:** summed from the `usage` of the transcripts of the sessions that ran in the worktree (`$CLAUDE_CONFIG_DIR`, `~/.claude` and the Orca profiles; `--transcripts <dir>` for another one). `tokens_in` includes the cache tokens. Without a transcript the fields are left out. There is no token cap.
- **Limits:**
  - A file in the person's home reaches both arms: on a machine whose `~/.claude/CLAUDE.md` still imports the frozen lessons file of kit/ADR-012 (D2 and the context, where it is named), the `without` arm gets most of the rules anyway, so a `no-signal` there says little (kit/ADR-012 D2 removes the import).
  - A worktree shares the repo's history: the spec forbids looking at later commits or the PR, but nothing enforces it.
  - A task whose base has no `scripts/agents/verify.py` is refused at `ab spec`; so a `--small` project, which has none, cannot run an A/B.
  - A mapped deviation type that no emitter writes is never detected: today only `guardrail-block` is written.
  - A run that is discarded leaves its `check_run` events without an `ab_run`, so the report counts them.
