# ADR-008 — Worktrees per epic, develop and test

## Status

Proposed (2026-11-29). It is accepted by merging the PR of lautioliver/barrilete-kit#375.

Origin: lautioliver/barrilete-kit#375, epic lautioliver/barrilete-kit#374.

Decided by @lautioliver in the chat (2026-11-29):
- One worktree per epic, worked serially, deleted when the epic closes (D2).
- Standalone issues and hotfixes are worked in a fixed worktree named `develop` (D1).
- What is pushed from `develop/` reaches the project's base branch through a PR: the agent never pushes a trunk branch and `guardrails.py` does not change (D1).
- A separate worktree to run the full suite, which stays until the epic closes (D3).
- The `develop/` folder follows the base branch set by the installation (`<BASE_BRANCH>`), without detecting anything new (D1).
- Releases and hotfixes stay as `git-workflow` defines them; this ADR does not change them (D5).
- The review worktree moves to `<repo>-wt/review-<pr>/` and the reviewer deletes it when done (D4).

The goal: keep what agents create in order and be able to clean it up fast, with no loose worktrees or chats.

## Context

- `prepare.sh --worktree` creates one worktree per issue in `<repo>-wt/<n>` (or `<n>-<desc>`), from `BASE`.
- `.claude/skills/orchestrate/cleanup.sh` removes `<repo>-wt/<n>` when the issue closes, unless its branch has an open PR.
- `.claude/agents/reviewer.md` creates `<repo>-review-<pr>-<suffix>` next to the repo and does not remove it. A manual cleanup on 2026-11-29 found orphan review worktrees, partial copies and loose files inside `<repo>-wt/` (lautioliver/barrilete-kit#373).
- With one worktree per issue, the number of folders grows with every issue, and a folder that is not a registered worktree has nobody to ask whether it is left over.
- The base branch is set by `init-template.sh` (`<BASE_BRANCH>`, `<BRANCH_RULE>`): `main`, or `develop` with the releases block of `git-workflow`.

## Decision

1. **D1. `<repo>-wt/develop/` for standalone issues and hotfixes.** It is a fixed worktree: it is never removed. Each issue (or hotfix) has its short branch (`claude/<n>-…`, `hotfix/<n>-…`) and is worked there, one at a time: the lock of `scripts/agents/worktree-lock.sh` guards it, and a second session fails with a warning that says who holds it. Each issue's branch comes off the project's base branch (`<BASE_BRANCH>`) and its PR goes to that branch: with base `develop`, to `develop`; with base `main`, to `main`. The folder is named `develop` in both cases. The agent never pushes the base branch.
2. **D2. `<repo>-wt/<N>/` for epic #N.** A single worktree for all the sub-issues of the epic, worked serially. It is removed when the epic closes. It uses the same format an issue uses today, so whatever already reads the folder (for example, a chat's epic in bk) recognizes it.
3. **D3. `<repo>-wt/<N>-test/` for the full suite.** A separate worktree to run the suite that does not fit the normal cycle (for example, the API one), created from the epic's worktree with the reference to it recorded. It stays until the epic closes and is removed with it.
4. **D4. `<repo>-wt/review-<pr>/` to review.** The reviewer creates its worktree there and removes it when done, with `git worktree remove`. It replaces `<repo>-review-<pr>-<suffix>` next to the repo.
5. **D5. Releases and hotfixes do not change.** They follow the releases block of `git-workflow`: `develop` → `release/vX.Y.Z` → PR to `main` → tag → back to `develop`; a hotfix comes off `main`, goes to `main` and always goes back to `develop`. The only new thing is that a hotfix is worked in `develop/` (D1). An agent does not cut releases, merge to `main` or create tags unless explicitly asked.
6. **D6. Everything else in `<repo>-wt/` is loose.** Whatever is not `develop/`, `<N>/` of an open epic, `<N>-test/` of an open epic or `review-<pr>/` is reported as loose (in bk, `bk sueltos`) and `cleanup.sh --delete` cleans it up. A worktree with uncommitted changes or unpushed commits is never removed, and `develop/` is never removed.
7. **D7. Disposable files do not go in `<repo>-wt/`.** Drafts, PR bodies and backups go in `$TMPDIR` (lautioliver/barrilete-kit#373).

## Consequences

- The number of worktrees stays bounded: one fixed, one (or two with the test one) per open epic and the reviews in progress.
- Cleaning up means looking at the state of the epics, not of each issue.
- Standalone issues no longer run in parallel with each other: they share `develop/`. To work on several at once, they are grouped in an epic.
- The sub-issues of an epic are worked one after another in the same worktree. `/orchestrate` no longer spreads sub-issues of the same epic in parallel.
- The `<repo>-wt/<n>` worktrees of issues already started stay valid until their issue closes.
- Projects on 0.9 get the change when they update the kit.

Implemented by: `prepare.sh` (lautioliver/barrilete-kit#376), `cleanup.sh` (lautioliver/barrilete-kit#377), the rule and `reviewer.md` (lautioliver/barrilete-kit#378) and, in bk, lautioliver/barrilete-workspace#79 and #80.

## Rejected alternatives

- **One worktree per issue, as today.** It leaves one folder per issue and cleanup depends on each one.
- **One worktree per sub-issue inside the epic's folder (`<N>/<n>`).** It keeps parallelism, but multiplies the folders again.
- **Detecting `origin/develop` with `git ls-remote`.** It duplicates the base branch the installation already sets and adds a network call to every `prepare.sh`.
- **Letting the agent push straight to `develop`.** It requires loosening `guardrails.py`, which blocks pushing to any trunk branch in every project.
- **Removing the test worktree when the suite ends.** The person preferred it to stay until the epic closes, to run it again without recreating it.
