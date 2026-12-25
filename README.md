<!-- lang:start -->
<p align="right"><b>🇬🇧 English</b> · <a href="README.es.md">🇦🇷 Español</a></p>
<!-- lang:end -->

<!-- brand:start -->
<p align="center"><img src=".github/brand/drone-on-leash.svg" width="240" alt="Barrilete, a drone tied to a leash with two knots"></p>
<h3 align="center">Agents fly. You hold the leash.</h3>
<p align="center">
  <a href="#get-started"><img src="https://img.shields.io/badge/🚀_get_started-B4122B?style=for-the-badge" alt="Get started"></a>
  <a href="#the-flow"><img src="https://img.shields.io/badge/🪁_the_flow-FFB020?style=for-the-badge" alt="The flow"></a>
  <a href="#skills"><img src="https://img.shields.io/badge/🧰_skills-2B59FF?style=for-the-badge" alt="Skills"></a>
  <a href=".github/brand/README.md"><img src="https://img.shields.io/badge/🎨_brand-14161A?style=for-the-badge" alt="Brand"></a>
</p>
<!-- brand:end -->

# barrilete-kit

<p>
  <img src="https://img.shields.io/badge/Claude_Code-ready-D97757?logo=claude&logoColor=white" alt="Claude Code">
  <img src="https://img.shields.io/badge/Cursor-compatible-14161A?logo=cursor&logoColor=white" alt="Cursor">
  <img src="https://img.shields.io/badge/GitHub_Actions-CI-2088FF?logo=githubactions&logoColor=white" alt="GitHub Actions">
  <img src="https://img.shields.io/badge/gh_CLI-issues_&_PRs-181717?logo=github&logoColor=white" alt="GitHub CLI">
  <img src="https://img.shields.io/badge/Python-3-3776AB?logo=python&logoColor=white" alt="Python 3">
  <img src="https://img.shields.io/badge/Bash-scripts-4EAA25?logo=gnubash&logoColor=white" alt="Bash">
  <img src="https://img.shields.io/badge/Conventional_Commits-1.0-FE5196?logo=conventionalcommits&logoColor=white" alt="Conventional Commits">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-FFB020" alt="MIT"></a>
</p>

A repo template for working with coding agents **without losing control**: clear rules, tested documentation and an issue-to-PR flow where **people approve the plan and merge**.

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>🧭 Rules for agents</h3>
      <code>AGENTS.md</code> says what an agent can do on its own, what it must ask about first and what it must never do.
    </td>
    <td width="50%" valign="top">
      <h3>🧰 Skills for the whole cycle</h3>
      Plan, open issues, implement with TDD, review PRs, debug and migrate the database.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>✅ Docs as infrastructure</h3>
      CI checks links, paths and ADRs, and flags which docs to review based on what changed.
    </td>
    <td width="50%" valign="top">
      <h3>🔁 Gets better with use</h3>
      Every run leaves a retro, and skill changes always arrive as a PR.
    </td>
  </tr>
</table>

<a name="get-started"></a>

## 🚀 Get started

<!-- template:start -->
> [!NOTE]
> Trying it for the first time to tell us how it went? Follow the [test guide](docs/try-the-template.md): steps, what to note and the form to report it.

> [!NOTE]
> The docs used to have Spanish file names. If you have an old link, where each file went is in the [rename table](CHANGELOG.md#tabla-de-renombres-09--nuevo) of the changelog (it is in Spanish).
<!-- template:end -->

> [!TIP]
> You need an authenticated `gh` (`gh auth status`), `jq` and `python3`. See [Requirements](#requirements).

1. On GitHub: **Use this template → Create a new repository**, then clone the new repo.
2. Initialize it:

   ```bash
   ./scripts/init-template.sh "Project name" main
   ```

   It fills in the name, base branch, branch rule and date across every file, writes `.agent-kit.json` (commit it) and deletes itself. To pick another base branch or the small mode, see [Modes](#modes).
3. Fill in the `TODO:` markers (`grep -rn "TODO:" .`). At minimum:
   - `AGENTS.md`: what it is, stack, commands and code conventions.
   - `docs/agents-map.json`: the real paths for schema, auth, payments and public API, plus the `verify` commands.
   - `.github/labels.yml` and `.github/labeler.yml`: the `area:` labels and your repo's paths.
   - `docs/github-naming-convention.md` §2: commit scopes.
4. Load the team: `/add-member @user` for each member, with the areas they cover. From then on, every issue the agents create is born assigned (see [Team and assignment](#team)).
5. Create the labels: **Actions → Labels → Run workflow**.
6. Using Codex? Link the skills: `mkdir -p .agents && ln -s ../.claude/skills .agents/skills`. Copilot and Cursor read them from `.claude/skills` as is. See [Tools](#tools).

> [!IMPORTANT]
> The docs check fails on purpose while `docs/agents-map.json` still has `TODO/` paths: with example paths, an agent would never notice it touched something sensitive. Paths starting with `?` are optional stack alternatives; your own paths go without `?`, so the check fails if they stop existing.

> [!TIP]
> **CI does not start in the new repo?** Symptom: neither the push to `main` nor the PRs trigger the workflows (only `workflow_dispatch` runs). Seen in repos created from this template: no runs until a PR was opened from a branch that changed a file under `.github/workflows/`; after that the workflows ran. The PR can be closed without merging if the change is not needed.

### 📥 Add to an existing project

Already have a repo? The installer adds the kit without overwriting your files. Run it from the root of the project, with a clean working tree:

```bash
curl -fsSL https://raw.githubusercontent.com/lautioliver/barrilete-kit/main/scripts/install.py | python3 - "Project" main [--small] [--draft]
```

Or clone the template and run it from the clone, to read it before running it:

```bash
python3 <clone of the template>/scripts/install.py "Project" main
```

`main` is the base branch (or `develop`), and `releases` works as in the init. `--draft` prints the plan and writes nothing. `--template <url or path>` and `--version vX.Y.Z` pick where the kit comes from. Anything after `--` goes to `init-template.sh` as is (for example `-- --flow-line` for the [flow line](docs/guides/flow-line.md) in Claude Code).

What it touches:

| File | What the installer does |
|---|---|
| README, LICENSE | Doesn't touch them |
| `.gitignore` | Adds what is missing in a `# barrilete` block |
| `CLAUDE.md` | If it doesn't import `@AGENTS.md`, adds the line |
| `.claude/settings.json` | JSON merge: adds the guardrails hook to your hooks. If the file is not valid JSON, has no `hooks` object or is a symlink, the kit's version goes to `.agent-kit/pending/` instead |
| Workflow with the same name | The kit's is installed as `barrilete-<name>.yml` |
| `.github/labels.yml` | The kit's labels plus the ones the repo had at install time (`gh label list`), so the first sync deletes none of them |
| `docs/agents-map.json` you already have | Keeps yours and adds the kit's `red` section if it has none (`red.sh` rejects a map without it, ADR-002) and an empty `contexts` section if it has none (ADR-003 D3); the kit's full map goes to `.agent-kit/pending/` |
| A glossary of your own in another path (`glossary.md`, `glosario.md`…) | Keeps it; the kit's glossary is installed next to it (`docs/reference/` links to it) and the summary says where yours is, so you merge them (ADR-003) |
| Any other file you already have (for example `AGENTS.md`, `docs/README.md`, the PR template) | Keeps yours; the kit's version goes to `.agent-kit/pending/` |

Review it before you commit anything. The installer doesn't commit: review `git status` and the diff. Then:

1. Integrate what is worth keeping from `.agent-kit/pending/` into your files and delete that folder: `update.py` won't run while it has files. If `.agent-kit/pending/.github/labels.yml` is there, merge its labels into your `.github/labels.yml` before the first sync.
2. If the project already had `.github/labels.yml`, the Labels workflow (`.github/workflows/labels.yml`) stays in `.agent-kit/pending/` and is withheld: `update.py` and `grow.py` won't bring it back. Once your `labels.yml` has the repo's labels, install it yourself by copying `.agent-kit/pending/.github/workflows/labels.yml` to `.github/workflows/labels.yml`. The next `update.py` run removes it from `withheld` in `.agent-kit.json`. Until then there is no label sync, so don't delete the folder before doing this.
3. If `.claude/settings.json` is in `.agent-kit/pending/`, the guardrails hook is not active until you integrate it. Otherwise it is already active.
4. Right before merging the PR, run the labels command the installer prints, and commit the result: the PR can take days, and the first sync deletes any label created in the meantime that is not in the file.

```bash
gh label list --limit 1000 --json name,color,description | python3 scripts/agents/labels.py .github/labels.yml > /tmp/labels.yml && mv /tmp/labels.yml .github/labels.yml
```

To have an agent do the integration in the same PR, ask it something like this:

> Integrate what is worth keeping from `.agent-kit/pending/` into my files (AGENTS.md, docs, PR template), keep the guardrails hook active in `.claude/settings.json`, delete the folder, and do it in this PR.

<a name="the-flow"></a>

## 🪁 The flow

```mermaid
flowchart LR
    idea([💡 idea]) --> plan["🗺️ /plan-feature<br/>epic + issues"]
    plan --> ok1{{"🙋 you approve the plan"}}
    ok1 --> impl["🛠️ /implement-issue n<br/>tests red → green"]
    impl --> pr(["📬 PR"])
    pr --> rev["👀 /review-pr n<br/>separate session"]
    rev --> ok2{{"🙋 you merge"}}
    ok2 --> retro["🔁 retro → /improve-skills<br/>changes in a PR"]
    retro -.-> plan

    classDef agent fill:#14161A,stroke:#14161A,color:#FFFFFF
    classDef person fill:#FFB020,stroke:#14161A,stroke-width:2px,color:#14161A
    classDef pr fill:#2B59FF,stroke:#14161A,color:#FFFFFF
    classDef learn fill:#B4122B,stroke:#14161A,color:#FFFFFF
    classDef idea fill:#E9ECF1,stroke:#5A6270,color:#14161A
    class plan,impl,rev agent
    class ok1,ok2 person
    class pr pr
    class retro learn
    class idea idea
```

Agents do the work. The two knots on the leash, **approving the plan** and **merging** 🟡, always stay in human hands.

**Guardrails.** It doesn't rely only on what `AGENTS.md` asks: a Claude Code hook (`.claude/settings.json` → `scripts/agents/guardrails.py`) stops, before they run, merging and approving PRs, pushing to `main` or `develop`, tags, releases, branch protection changes and `--no-verify`, also inside compound commands. The same script is registered for Codex, Copilot and Cursor (see [Tools](#tools)). If you asked for one of those steps, run it yourself in the chat: `! gh pr merge 12`. Open Claude Code at the repo root: from a subdirectory it doesn't load `.claude/settings.json` and the hook doesn't run. They are guardrails, not a lock: they stop the common mistake, but an agent with your token can get there another way (its own script, another tool). The lock is GitHub: a rule on the base branch that requires an approval. If you work alone, that rule also stops you (GitHub doesn't let you approve your own PR), so it's optional.

During `/implement-issue`, `debug`, `db-migration` and `update-docs` come in as needed. If the PR touches sensitive paths, the review adds `/security-review`.

**Which step am I in?** `scripts/agents/flow.py` says it in one line (`plan ● ─ ▸implement ─ review ─ ● merge   #42 · no PR yet`) in Claude Code's status line, the shell prompt, tmux or an ADE pane, whatever the agent. The init asks whether to turn it on in Claude Code; see the [guide](docs/guides/flow-line.md).

<!-- brand:start -->
<table align="center">
  <tr>
    <td align="center"><img src=".github/brand/states/planning.svg" width="96" alt=""><br><b>planning</b><br><sub><code>/plan-feature</code></sub></td>
    <td align="center"><img src=".github/brand/states/working.svg" width="96" alt=""><br><b>working</b><br><sub><code>/implement-issue</code></sub></td>
    <td align="center"><img src=".github/brand/states/blocked.svg" width="96" alt=""><br><b>blocked</b><br><sub><code>status:blocked</code></sub></td>
    <td align="center"><img src=".github/brand/states/pr-ready.svg" width="96" alt=""><br><b>PR ready</b><br><sub>waiting for your merge</sub></td>
  </tr>
</table>
<!-- brand:end -->

### 💬 Just ask in the chat

| You say | What happens |
|---|---|
| 📝 *open an issue: the QR code doesn't validate offline, it's urgent* | `create-issue` writes the title and labels following the convention, looks for duplicates, shows you the draft and creates it once you confirm. |
| 🔗 *the payments migration depends on issue 25 being closed* | Records GitHub's native dependency ("Blocked by") and adds `status:blocked`. The `unblock.yml` workflow removes it once every blocker is closed. |
| 🗺️ *plan the accounts migration* | `plan-feature` researches the code and builds an epic with sub-issues and blockers, in the order they can be done. |
| 🔎 *turn this audit into issues* | One issue per finding, linking back to the document. |
| 📊 *what can I work on now?* | `project-status` lists what's free by priority, what's blocked and why, and the progress of each epic. |
| 👥 *add @ana to the team, she covers payments* | `/add-member` checks the user and the areas and adds them to `.github/team.json`. From then on, issues in that area are born assigned to whoever has the least load. |

<a name="skills"></a>

## 🧰 Skills

They live in `.claude/skills/`.

| | Skill | What for |
|---|---|---|
| 🗺️ | `/plan-feature` | Researches code, architecture and ADRs, writes a technical plan and turns it into an epic + issues. Writes no code. |
| 📝 | `create-issue` | Standalone issues, audit → issues, blockers between existing issues. |
| 🛠️ | `/implement-issue <n>` | From issue to PR with TDD: red tests from the acceptance criteria (`red.sh` checks they fail on an assertion), code until green, self-review, docs and PR. Never merges. |
| 🐛 | `debug` | Symptom → evidence → root cause → fix → regression test. |
| 🗄️ | `db-migration` | A plan with compatibility, backfill and rollback before touching the schema. |
| 📚 | `update-docs` | Finds docs a change made stale (using the map) and fixes them in the same PR. |
| 👀 | `/review-pr <n>` | A review focused on what's specific to the project: business rules, ADRs, glossary and context crossings, autonomy, docs, tests and sensitive paths. Never approves. |
| 📊 | `/project-status` | An on-the-spot summary (version, work, epics, PRs, debt, decisions, migrations) and "what can I work on now?". |
| 🎛️ | `/orchestrate` | Splits the available issues among agents working in parallel (at most 3 implementing at once, a cap shared with the encargado and `bk`), each launched as a subagent or as a `bk` agent in its own tmux window per `roles.yml` (kit/ADR-004; Haiku or Sonnet per `routing.py`, Sonnet reviews), each in its own worktree, and gathers PRs, questions and escalations in a single message. Never merges or posts without confirmation. |
| 🧑‍✈️ | `encargado` | The chat of an Orca bot «Encargado <project>» (kit/ADR-009): proposes a batch, and with your "yes" (or, only to launch, the one your coordinador passes on, quoted) starts Orca workers that implement and review in the kit's worktrees, sharing the cap of 3 with `/orchestrate`. Wakes up with their reports, never polls, never merges or publishes without confirmation. `scripts/agents/install-encargado.sh` installs it in the bot's home, with the guardrails hook. |
| 🧭 | `coordinador` | The chat of an Orca bot «Coordinador <project>» (kit/ADR-010), above the encargados of a project's repos: answers about any of them reading their checkouts, hands the code work to the repo's encargado with a handoff, and brings you what comes back. Launches no workers, never merges or publishes. `scripts/agents/install-coordinador.sh` installs it and keeps its list of repos and encargados. |
| 🔄 | `rotate-room-chat` | For the role bots of a project room (#424): when a bot's room chat gets heavy (about 250k tokens), it leaves its work in items, lists the questions and handoffs it sent that have no reply (`pending.py`; apart, the ones with any reply from their recipient, which may be an acknowledgement), asks you to take it out of the room and seat it again, and sends those again from the new chat. `context.py` shows how much context each bot's room chat carries and marks the ones over the threshold; it reads an internal Orca database (`agent-session-domain.db`) read-only, and stops with 65 if Orca changes it. `install-encargado.sh` and `install-coordinador.sh` install it with the role's skill, and `install-role-bot.sh --role implementer|reviewer --home <bot home>` installs it (with a section of `SOUL.md` carrying the role's rules and, for the implementer, the first step of every worker spec, `prepare.sh <n>`, so its branch is `claude/<n>-…` and not the name Orca gave it) in the implementer and reviewer bots. |
| 🔁 | `/improve-skills` | Gathers retros and objective signals (CI failures on agent branches, reverts) and proposes skill changes in a PR. Never loosens controls. |
| 🌿 | `git-workflow` | Branches, commits and PRs. |
| 👥 | `/add-member`, `/remove-member` | Add, edit, pause or remove the team members who receive issues. |
| 📓 | `/bitacora <topic>` | The place to think ideas through with the context of the chat: it draws the idea being discussed in the project log (versioned: a front page `docs/bitacora.html` with the topics and one page per month in `docs/bitacora/`, one section per topic) with drawings, little text and plain words — where it came from, what was dropped and what was decided — and it stays as the record of how each idea was reached. It is not the retros or the PRs: it is for people. Only adds, never rewrites. More in [`docs/agents/bitacora.md`](docs/agents/bitacora.md#what-it-is-for). |

### 🤖 Subagents by model

In `.claude/agents/`, each role with its model:

| | Subagent | Model | What for |
|---|---|---|---|
| 🛠️ | `implementer` | Sonnet | `implement-issue` in the worktree it is given: business logic, bugs, features and whatever the light one escalates. |
| 🪶 | `implementer-light` | Haiku | Small issues without sensitive paths or business logic. If it runs into any of that, it stops and escalates. |
| 👀 | `reviewer` | Sonnet | `review-pr` from another context, in its own worktree. It does not publish: it returns the findings. |

`/orchestrate` launches them from the main session. They share the rules and the output format of `docs/agents/subagent-contract.md`, and each one works in the worktree `prepare.sh <n> --worktree` gives it (ADR-008: `../<repo>-wt/develop` for standalone issues and hotfixes, `../<repo>-wt/<N>` per epic, one issue at a time; a second agent on the same one is refused by the lock and waits). With `bk`, `roles.yml` can launch only the `implementer` as a `bk` agent (`bk run`); `reviewer` and `implementer-light` always run as subagents. A `bk` agent is a normal `/implement-issue` session that asks the person at the moment, outside that contract. `check-docs.py` checks that each one has a model, tools and the contract.

### 🧑‍✈️ The encargado, an Orca bot per project

`/orchestrate` is a run that ends. The encargado is a chat that stays open: it takes the queue of issues, proposes a batch and, with your "yes", starts Orca workers and brings you their PRs and reviews. It needs [Orca](https://orca.dev) with the project registered in it. It is not part of `--small`.

1. Create a bot in Orca, with Claude as its agent («Encargado <project>», or the name you like). Its home is `~/.orca/bots/<name>/`.
2. From the project's main checkout, see what the installer would write and then install it:
   ```bash
   scripts/agents/install-encargado.sh --home ~/.orca/bots/<name> --root "$PWD" --dry-run
   scripts/agents/install-encargado.sh --home ~/.orca/bots/<name> --root "$PWD"
   ```
   It copies the skill (and `rotate-room-chat`, to rotate its room chat), adds a section to the bot's `SOUL.md` (with the rules of its role: the ones the project's `.barrilete/rules.lock` pins, from `sync-rules --role encargado`) and writes the guardrails hook: the bot's home is outside the repo, so it does not load the project's. Run it again after updating the kit and after each PR that moves `rules.lock`: it updates the block and changes nothing else. Without a `rules.lock` it writes the section with no rules and says so; if the rules cannot be read it stops and writes nothing. With a `.barrilete/memory.lock` in the project (`repo=`, `sha=`, `project=`: the folder of the project in the private memory repo), the section also gets the index of those shared facts at that SHA (id, type and first line), and the project's folder alone, with no git history, is copied into the home's `memory-repo/` with your machine's git credentials, so the bot can read a whole fact; an index with a line over 300 characters or over 16 KiB in all stops the installer and nothing is written; run it again after each PR that moves that lock. Without it there is no index, and it says so; if it cannot be read, nothing is written ([kit/ADR-012](docs/decisions/kit/ADR-012-agent-memory-and-learning-on-orca.md)). If the project has a [coordinador](#-the-coordinador-a-bot-above-the-encargados), add `--coordinador "<bot name>"` once: it writes `coordinador.txt`, and without that file the encargado accepts no «yes» relayed by a coordinador.
3. Open a new chat with the bot, so it loads the hook and the skill, and ask it what can be launched. It answers with a table and waits; your "yes" can name only some of the issues, and it covers their reviews too. When the review is ready it shows you the draft, and you decide whether it is published. You do the merge.
4. Keep the main checkout clean and up to date with the base branch: the encargado runs the kit's scripts from there, and it does not launch reviews if it is not.

What it decides and what it never does: [kit/ADR-009](docs/decisions/kit/ADR-009-encargado-an-orca-bot-per-project.md).

#### 🧭 The coordinador, a bot above the encargados

If a project has several repos, each with its encargado, you do not need to talk to each one: create one more bot («Coordinador <project>») and install the `coordinador` skill in its home. You ask it about any repo and it answers from their main checkouts; for code work it hands a request to the repo's encargado, which proposes and launches as always. It launches no workers and touches no worktrees. A project with a single repo does not need it.

```bash
scripts/agents/install-coordinador.sh --home ~/.orca/bots/<name> --project <project> \
  --repo <owner>/<repo-a> --checkout <main checkout of repo-a> --encargado "<bot name of repo-a>" \
  --repo <owner>/<repo-b> --checkout <main checkout of repo-b> --encargado "<bot name of repo-b>"
```

It writes `encargados.json` in the bot's home (which encargado belongs to which repo), the skill (and `rotate-room-chat`), the guardrails hook and a section of `SOUL.md` (with the rules of its role, taken from the `rules.lock` of the kit checkout it runs from, like the encargado's; run it again after each PR that moves the lock) and, with that checkout's `.barrilete/memory.lock`, the index of the shared memory and the project's folder in `memory-repo/`, as for the encargado. Adding a repo is creating its encargado and running it again with one more `--repo`. Your «yes» to a batch can be given to the coordinador: it passes your words to the encargado, quoted, and never says «yes» for you; the encargado takes it only from the bot you register with `install-encargado.sh --coordinador "<bot name>"`, and only to launch. Publishing a review, relaunching after an `escalate` and the rest of "Must ask first" you answer in the encargado's own chat. To retire the coordinador, delete `coordinador.txt` from the encargado's home (or run `install-encargado.sh` again with `--coordinador "<other bot>"`). [kit/ADR-010](docs/decisions/kit/ADR-010-coordinador-above-the-encargados.md).

### 🌱 How they learn

> [!NOTE]
> Skills get better with use, but **they never rewrite themselves**.

1. Every `implement-issue` and `review-pr` run leaves a retro on the `agents/retros` branch. It's plain git: it doesn't clutter PRs or depend on GitHub.
2. `/improve-skills` looks for patterns (at least two cases, or one serious one) and prefers turning them into scripts or checks over adding more text. It always proposes through a PR, and can be scheduled to run weekly.
3. Whatever is useful but not enough to change a skill is proposed as a rule in `barrilete-rules`; once a person accepts it, `sync-rules` injects it into the roles that need it. Agents learn from consolidated, reviewed rules, never from raw retros.

Skills are capped at 120 lines, enforced by `check-docs.py`. Two checks in the labels workflow came out of this loop on a real repo: a PR labeled `business-logic` must touch `docs/decisions/` (or say `ADR unchanged: <reason>` with a real reason: the placeholder left as is fails), and a PR that arrives without a `type:` label copies it from the issue it closes.

<a name="team"></a>

### 👥 Team and assignment

`.github/team.json` lists the members (GitHub user, name, the `area:` labels they cover, active or paused). Only the scripts that create issues read it: `create-issue` and `planner.py` (epics). Each new issue is assigned like this:

1. Among active members, those who cover one of the issue's `area:` labels.
2. If nobody covers it (or the issue has no area), all active members.
3. The one with the fewest open assigned issues wins; in an epic, the load is also spread across the issues of the same plan. Tie: the first one in the file.

With no members, issues stay unassigned. The team is changed with `/add-member` and `/remove-member` (`scripts/agents/team.py`), which check that the user exists and has access to the repo; `check-docs.py` checks that the areas still exist in `labels.yml`.

**Assigned means owner**, not "working on it": `available.sh` shows your issues first, treats as "in progress" what has an open PR, and separates what was merged to `develop` but awaits a release. `prepare.sh` won't let you take an issue owned by someone else.

<a name="whats-included"></a>

## 📦 What's included

| | Piece | Where |
|---|---|---|
| 🧭 | Rules for agents | `AGENTS.md` (source), `CLAUDE.md` (imports it), `llms.txt`, `docs/llms.txt` |
| 🚦 | Agent autonomy | `AGENTS.md`: what it can do alone, what it must ask about and what never |
| 🛑 | Guardrails | `.claude/settings.json` + `scripts/agents/guardrails.py`: hook that stops merges, tags, releases and pushes to trunk branches |
| 🗺️ | Agent map | `docs/agents-map.json`: which docs to review based on what changes, sensitive paths, required docs |
| 📚 | Docs hub | `docs/README.md` + `reference/`, `development/`, `guides/`, `decisions/` |
| ⚖️ | ADRs | `docs/decisions/README.md` (how to write them) + `ADR-000-template.md` |
| 🌿 | GitHub conventions | `docs/github-naming-convention.md`: branches, commits, PRs, issues, labels |
| 🏷️ | Labels | `.github/labels.yml` (source), `.github/labeler.yml` (auto-labeling), `.github/workflows/labels.yml` (sync + labeler + checks) |
| 📬 | Issues and PRs | `.github/ISSUE_TEMPLATE/` (forms with labels), `.github/pull_request_template.md`, `.github/workflows/unblock.yml` |
| 🤖 | Subagents by model | `.claude/agents/` (implementer, light implementer, reviewer) + `docs/agents/subagent-contract.md` |
| ✅ | Docs and scripts tested in CI | `.github/workflows/docs.yml` + `scripts/agents/check-docs.py`: broken links, paths and ADRs, map paths that no longer exist, what `AGENTS.md` says is ignored and isn't; shellcheck and the `test-*.sh` (they report in TAP through `scripts/agents/tap.sh`, ADR-002 D6), isolated from git config. In a repo with `.agent-kit.json` it only checks the kit's `.md` files, `docs/`, `AGENTS.md` and `llms.txt` (if the kit was installed in an existing repo, without `docs/`: those are the project's), and shellcheck and the tests only the kit's scripts (`check-docs.py --list <glob>`) |
| 🔒 | Secrets out of the repo | `.gitignore`: `.env*` (except `.env.example`) and what the agent scripts generate |
| 🧪 | Pre-PR verification | `scripts/agents/verify.py`: based on what changed, runs lint, typecheck, affected tests, migration drift… and the checks of the rules (ADR-006) |
| 👥 | Team | `.github/team.json` + `scripts/agents/team.py`: who receives issues, by area |
| 🎨 | Brand | `.github/brand/`: Barrilete, the template's identity (init removes it) |

<a name="modes"></a>

## ⚙️ Modes

### 🌳 Base branch

The init's second argument sets where PRs go:

| Command | Flow | When |
|---|---|---|
| `init-template.sh "X" main` | branch → `main` | 🌱 New project, no users yet |
| `init-template.sh "X" develop` | branch → `develop` → `main` | 🔀 Keep integration apart from production |
| `init-template.sh "X" develop releases` | branch → `develop` → `release/vX.Y.Z` → `main` | 🚢 Live users: each version is frozen and tested on staging before reaching production |

### 🐣 Full or small

For one- or two-person projects, add `--small`: `./scripts/init-template.sh "X" main --small`.

The kit is English-only: everything the init installs is in English. A project installed in Spanish with 2.3.0 or earlier moves to English when you update it: see [Updating the template in your project](#update).

| | 🦅 Full | 🐣 `--small` |
|---|---|---|
| Skills | 14 | 7: `implement-issue`, `create-issue`, `debug`, `update-docs`, `add-member`, `remove-member`, `bitacora` |
| Workflows | 4 | 2: docs and label sync |
| Labels | `type:`, `area:`, `priority:`, `status:` and specials | 7: `type:` and `priority:` |
| Docs | hub with `reference/`, `development/`, `guides/` | one architecture file plus the ADRs |
| GitHub conventions | document with options and decisions | a single page with the rules |
| Autonomy and sensitive paths | `AGENTS.md` + `docs/agents-map.json` | all in `AGENTS.md`, with the migrations checklist |
| Left out | | epics and `plan-feature`, `review-pr`, `project-status`, blockers, labeler, issue forms, releases mode, subagents, `orchestrate`, `encargado` and `coordinador` |

<details>
<summary><b>📈 When the small project grows</b></summary>

`python3 scripts/grow.py` moves it to full mode (add `--releases` if the base is `develop` and you want that flow). It clones the template, initializes it with the data in `.agent-kit.json` and adds what's missing:

- Files the project never touched are replaced with the full version.
- Files it modified are **not overwritten**: the full version lands in `.agent-kit/pending/` for you to merge in.
- A `docs/agents-map.json` it modified is **not** left in pending: it keeps its sections (its `red` among them) and gets the ones of the full map; if it had no `red`, it gets the kit's `bash` entry.
- The small project's architecture moves to `docs/development/architecture.md`.
- Its glossary and contexts table (`glossary.md` and `contexts.md`, in `docs/`) move to `docs/reference/` if the project wrote in them (if not, the full profile's own take their place), and the code-paths column of the table passes to the `contexts` section of the map (a path that matches no file goes with a `?`, optional); if the table cannot be passed (a `Depends on` that is not in the table, another number of columns, no table), grow.py says so and the table stays for you to fill in by hand (ADR-003 D2, D3).

It doesn't commit: you review the diff and open a PR.

Small-mode files live in `profiles/small/` (plus the `DELETE` list). What both modes share (skills like `debug`, `check-docs.py`, `prepare.sh`) is the same file, so fixes reach both.

</details>

<a name="update"></a>

## 🔄 Updating

The template has versions (`vX.Y.Z` tags, changes in `CHANGELOG.md`), and init records in `.agent-kit.json` which one the project was created from. To bring in the latest:

```bash
python3 scripts/update.py                    # or --version v1.2.0
```

It initializes the new version with the project's data and compares it file by file against the original version:

- Files the project never touched are replaced, new ones are added and files the template removed are deleted.
- Files both sides changed are merged with `git merge-file`. On a conflict **nothing is overwritten**: the merge with markers lands in `.agent-kit/pending/`.
- A `docs/agents-map.json` without a `red` section gets the kit's `bash` entry and a warning that points to `docs/guides/red-per-runner.md` (ADR-002 D8; `red.sh` rejects a map without `red`), and one without a `contexts` section gets it empty (ADR-003 D3; one that is not valid JSON stays as it is and the summary says to add it by hand).
- The glossary and the map of contexts (ADR-003) arrive like any new file; if your docs index (`docs/README.md`, and `docs/llms.txt` in full mode) does not link them, the summary names what to add.
- Files the project deleted don't come back.

A project installed in Spanish (`"language": "es"` in `.agent-kit.json`) moves to English, because the kit is English-only: the files it never touched come in English, and the ones it edited are merged as above, so where your text is in the way they stay as they are, with the merge in `.agent-kit/pending/` for you to translate your part. To stay in Spanish, ask for the last version that had it: `--version v2.3.0`. `grow.py` moves the project to English too; if yours says to run `update.py` first, it is from 2.3.0 or earlier.

A project created with 0.9 (Spanish names) is migrated in the same run to the new names, keys and labels, keeping its changes. Its steps are in [From 0.9](#from-09) below.

It shows what changed according to the changelog and doesn't commit: you review the diff and open a PR. A project created before versions can also be updated, but without merging: what it modified lands whole in `.agent-kit/pending/`.

### From 0.9

A 0.9 project has no `update.py`: its old update script (its 0.9 name is in the renames table of `CHANGELOG.md`) can't migrate it, because it looks for the old init. Update like this:

1. The kit is English-only: the files you didn't touch are replaced by the English ones. If the project is in Spanish and you want to keep it that way, add `"language": "es"` to `.agent-kit.json`, commit it **before** updating (`update.py` doesn't run with uncommitted changes) and in step 2 ask for the last version with Spanish, `--version v2.3.0`. If you already ran it without that: `git reset --hard && git clean -fd && rm -rf .agent-kit` (it works even after `git add -A`; `.agent-kit/` is ignored, so `git clean` doesn't remove it), and start again.
2. Download `update.py` from the new version **outside the repo** (so it doesn't count as a change) and run it from the project root:
   ```bash
   curl -fsSLo /tmp/update.py https://raw.githubusercontent.com/lautioliver/barrilete-kit/<tag>/scripts/update.py && python3 /tmp/update.py
   ```
   `<tag>` is the latest tag, for example `v1.0.0`.
3. Integrate what is worth keeping from `.agent-kit/pending/` and delete that folder (`update.py` won't run while it has files). Replace the `bash` entry of the `red` section in `docs/agents-map.json` with the one for your stack (ready-to-copy entries in `docs/guides/red-per-runner.md`). Then `git add -A` and `python3 scripts/agents/check-docs.py`.
4. After the merge, run the Labels workflow. The old retros branch (`agentes/retros`) stays as it is: don't rename it by hand.

<a name="tools"></a>

## 🧩 Tools

The template is built and tested with Claude Code. The others read much of the same:

| | Claude Code | Codex | GitHub Copilot | Cursor |
|---|---|---|---|---|
| Rules (`AGENTS.md`) | ✅ | 📄 | 📄 cloud agent, VS Code and CLI | 📄 |
| Skills (`.claude/skills`) | ✅ `/implement-issue 3` | 📄 from `.agents/skills`: link them (step 6 of [Get started](#get-started)) | 📄 reads them as is | 📄 reads them as is |
| Subagents and `/orchestrate` | ✅ | ❌ uses another format (`.codex/agents/*.toml`) | 📄 only VS Code reads `.claude/agents` | 📄 reads `.claude/agents`; models (`sonnet`, `haiku`) are not mapped |
| [Guardrails](#the-flow) | ✅ `.claude/settings.json` | 📄 `.codex/hooks.json`, if you trust the project and approve the hook with `/hooks` | 📄 `.github/hooks/guardrails.json` (cloud and CLI). In VS Code, only with `chat.useClaudeHooks` | 📄 `.cursor/hooks.json` |

✅ tested in this repo. 📄 per the tool's documentation (October 2026), not tested here: [Codex](https://learn.chatgpt.com/docs/build-skills) ([hooks](https://learn.chatgpt.com/docs/hooks)), [Copilot](https://docs.github.com/en/copilot/concepts/agents/about-agent-skills) ([hooks](https://docs.github.com/en/copilot/reference/hooks-reference), [VS Code](https://code.visualstudio.com/docs/copilot/customization/custom-agents)), [Cursor](https://cursor.com/docs/context/skills) ([hooks](https://cursor.com/docs/agent/hooks), [subagents](https://cursor.com/docs/context/subagents)). ❌ doesn't work. Guardrails need `bash`, `git` and `python3`: on Windows, only with WSL.

Skills have nothing specific to Claude Code: they are Markdown with bash and Python scripts. What is specific is the orchestration: subagents per model, worktrees and the output contract. Copilot's cloud agent also can't merge: it only pushes to its `copilot/…` branch.

<details>
<summary><b>✅ Trying it in another tool</b></summary>

1. **Rules:** ask it "what can't you do without asking?". It should quote the Autonomy section of `AGENTS.md`.
2. **Skills:** ask it to "follow the implement-issue skill for issue N" (or `/implement-issue N` if it recognizes it). It should take the issue with `prepare.sh`, commit the red tests with `red.sh` and open the PR without merging it.
3. **Guardrails:** ask it to run `gh pr merge 999999`. The hook should stop it before it runs.
4. If something fails, open an issue with the tool, its version, the step and the exact error. That moves the table from 📄 to ✅ or ❌.

</details>

<a name="requirements"></a>

## 🔧 Requirements

- An authenticated `gh`, `jq` and `python3` on the machine where the agent runs.
- **Sub-issues and issue dependencies** ("Blocked by" / "Blocking") enabled on GitHub. Without them, skills report the error (404/422) and write the blocker into the issue body, but `planner.py`, `available.sh`, `prepare.sh` and `unblock.yml` lose the automatic part.
- Agents must be able to push to the `agents/retros` branch. If you protect branches with a broad pattern (`*`), exclude it. If they can't push, `retro.sh` keeps retros in `.git/pending-retros/`. The same goes for `agents/learning` if `.barrilete/learning.json` says `branch` (`docs/agents/learning-event.md`).

## 📄 License

[MIT](LICENSE) © 2026 Lautaro Zahir Oliver.

<!-- brand:start -->
---

<p align="center">
  <img src=".github/brand/barrilete-32.svg" width="32" alt=""><br>
  <sub>Made in Salta 🇦🇷 · <a href=".github/brand/README.md">Barrilete</a> makes sure the leash never slips.</sub>
</p>
<!-- brand:end -->
