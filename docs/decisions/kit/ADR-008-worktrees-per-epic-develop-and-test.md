# ADR-008 — Worktrees per epic, develop and test

## Status

Accepted (2026-11-30). @lautioliver approved it by merging lautioliver/barrilete-kit#379 on 2026-11-30, D1 to D7 as they are in 7ba4fe0.

Origin: lautioliver/barrilete-kit#375, epic lautioliver/barrilete-kit#374.

Decided by @lautioliver in the chat (2026-11-29):
- One worktree per epic, worked serially, deleted when the epic closes (D2).
- Standalone issues and hotfixes are worked in a fixed worktree named `develop` (D1).
- What is pushed from `develop/` reaches the project's base branch through a PR: the agent never pushes a trunk branch and `guardrails.py` does not change (D1).
- A separate worktree to run the full suite, which stays until the epic closes (D3).
- The `develop/` folder follows the base branch set by the installation (`<BASE_BRANCH>`), without detecting anything new (D1).
- Releases and hotfixes stay as `git-workflow` defines them; this ADR does not change them (D5).
- The review worktree moves into `<repo>-wt/` and the reviewer deletes it when done (D4).

Proposed by the agent after the review of #379 and confirmed without changes by @lautioliver in the chat (2026-11-30):
- The review worktree keeps a suffix, `review-<pr>-<suffix>/`, and is loose once its PR is closed (D4, D6).
- The release PR `release/vX.Y.Z` → `main` is merged with a merge commit, not squash (D5).
- Inside `<N>/`, one branch and one PR per sub-issue, in series and not stacked (D2); `<N>-test/` is on a detached HEAD (D3).
- `develop/` goes back to a detached HEAD on `origin/<base>` when each issue ends (D1).

The goal: keep what agents create in order and be able to clean it up fast, with no loose worktrees or chats.

## Context

- `prepare.sh --worktree` creates one worktree per issue in `<repo>-wt/<n>` (or `<n>-<desc>`), from `BASE`.
- `.claude/skills/orchestrate/cleanup.sh` removes `<repo>-wt/<n>` when the issue closes, unless its branch has an open PR.
- `.claude/agents/reviewer.md` creates `<repo>-review-<pr>-<suffix>` next to the repo and does not remove it. A manual cleanup on 2026-11-29 found orphan review worktrees, partial copies and loose files inside `<repo>-wt/` (lautioliver/barrilete-kit#373).
- With one worktree per issue, the number of folders grows with every issue, and a folder that is not a registered worktree has nobody to ask whether it is left over.
- The base branch is set by `init-template.sh` (`<BASE_BRANCH>`, `<BRANCH_RULE>`): `main`, or `develop` with the releases block of `git-workflow`.

## Decision

1. **D1. `<repo>-wt/develop/` for standalone issues and hotfixes.** It is a fixed worktree: it is never removed. Each issue (or hotfix) has its short branch (`claude/<n>-…`, `hotfix/<n>-…`) and is worked there, one at a time: the lock of `scripts/agents/worktree-lock.sh` guards it, and a second session fails with a warning that says who holds it. A standalone issue's branch comes off the project's base branch (`<BASE_BRANCH>`) and its PR goes to that branch: with base `develop`, to `develop`; with base `main`, to `main`. A hotfix is the exception: it comes off `main`, its PR goes to `main` and it goes back to `develop` as D5 says, whatever the base. The folder is named `develop` in both cases. The agent never pushes the base branch. When an issue ends (PR opened), `develop/` goes back to a detached HEAD on `origin/<base>`, so the merged branch can be deleted and the next issue starts clean; to fix a PR under review, its branch is checked out again with a clean tree.
2. **D2. `<repo>-wt/<N>/` for epic #N.** A single worktree for all the sub-issues of the epic, worked serially: one branch and one PR per sub-issue, not stacked; the next sub-issue's branch is checked out in the same worktree once the previous PR is merged. It is removed when the epic closes. An epic is an issue with sub-issues on GitHub, the same test `herdr_epica.py` in bk uses, so `cleanup.sh` tells `<N>/` of an epic from `<n>/` of an old issue. It uses the same format an issue uses today, so whatever already reads the folder (for example, a chat's epic in bk) recognizes it.
3. **D3. `<repo>-wt/<N>-test/` for the full suite.** A separate worktree to run the suite that does not fit the normal cycle (for example, the API one), created from the epic's worktree on a detached HEAD at its tip (a branch cannot be in two worktrees), with the path of the epic's worktree recorded in the test worktree's git directory. `prepare.sh --name test` must not produce this name for an issue. It stays until the epic closes and is removed with it.
4. **D4. `<repo>-wt/review-<pr>-<suffix>/` to review.** The reviewer creates its worktree there and removes it when done, with `git worktree remove`. The suffix keeps two reviews of the same PR from clashing, as `reviewer.md` does today. It replaces `<repo>-review-<pr>-<suffix>` next to the repo.
5. **D5. Releases and hotfixes do not change.** They follow the releases block of `git-workflow`: `develop` → `release/vX.Y.Z` → PR to `main` → tag → back to `develop`; a hotfix comes off `main`, goes to `main` and always goes back to `develop`. The PR `release/vX.Y.Z` → `main` is merged with a merge commit, not squash: with squash, `develop` and `main` diverge and every release brings conflicts. The only new thing is that a hotfix is worked in `develop/` (D1). An agent does not cut releases, merge to `main` or create tags unless explicitly asked.
6. **D6. Everything else in `<repo>-wt/` is loose.** Whatever is not `develop/`, `<N>/` of an open epic, `<N>-test/` of an open epic or `review-<pr>-<suffix>/` of an open PR is reported as loose (in bk, `bk sueltos`) and `cleanup.sh --delete` cleans it up. A worktree with uncommitted changes or unpushed commits is never removed, and `develop/` is never removed.
7. **D7. Disposable files do not go in `<repo>-wt/`.** Drafts, PR bodies and backups go in `$TMPDIR` (lautioliver/barrilete-kit#373).

## Consequences

- The number of worktrees stays bounded: one fixed, one (or two with the test one) per open epic and the reviews in progress.
- Cleaning up means looking at the state of the epics, not of each issue.
- Standalone issues no longer run in parallel with each other: they share `develop/`. To work on several at once, they are grouped in an epic.
- The sub-issues of an epic are worked one after another in the same worktree. `/orchestrate` (ADR-004) launches up to three implementers in parallel today, each with its own worktree; with this ADR, a second implementer on the same epic or on `develop/` is refused by the lock and waits, and `bk run` (ADR-005) launches in the worktree `prepare.sh` returns. Parallelism stays between different epics.
- `prepare.sh --name` keeps working for the second PR of an issue, but the `<n>-<desc>` folder it creates is loose under D6.
- The `<repo>-wt/<n>` worktrees of issues already started stay valid until their issue closes.
- Projects on 0.9 get the change when they update the kit.

Implemented by: `prepare.sh` (lautioliver/barrilete-kit#376), `cleanup.sh` (lautioliver/barrilete-kit#377), the rule and `reviewer.md` (lautioliver/barrilete-kit#378) and, in bk, lautioliver/barrilete-workspace#79 and #80.

## Rejected alternatives

- **One worktree per issue, as today.** It leaves one folder per issue and cleanup depends on each one.
- **One worktree per sub-issue inside the epic's folder (`<N>/<n>`).** It keeps parallelism, but multiplies the folders again.
- **Detecting `origin/develop` with `git ls-remote`.** It duplicates the base branch the installation already sets and adds a network call to every `prepare.sh`.
- **Letting the agent push straight to `develop`.** It requires loosening `guardrails.py`, which blocks pushing to any trunk branch in every project.
- **Removing the test worktree when the suite ends.** The person preferred it to stay until the epic closes, to run it again without recreating it.

## Amendment 2026-11-30

Decided by @lautioliver in the chat, 2026-11-30, in the work on lautioliver/barrilete-kit#377 (recorded on the issue). The accepted text above is not rewritten.

- **D2:** `cleanup.sh` does not look for sub-issues to tell an epic's `<N>/` from an issue's `<n>/`: it removes both when their number closes, so the result is the same without the extra call.
- **D6:** a `<n>/` or `<n>-<desc>/` of an issue that is still open is not loose: it is left alone until the issue closes (and while its branch has an open PR). A folder whose name starts with digits but is not an issue on GitHub (404, for example `2024-notes/`) is loose.
- **D6:** besides uncommitted changes and unpushed commits, `cleanup.sh` never removes a worktree held by the lock of a live agent, and it checks again right before removing each one. Commits that are not on origin but are the head of one of its closed or merged PRs (a squash merge with the branch deleted, a review on `refs/review`) count as pushed.

## Amendment 2026-12-14

By ADR-009 D11 (lautioliver/barrilete-kit#391, PR #396), accepted by @lautioliver in the chat. **D4 changes only under the encargado:** the encargado creates the reviewer's `<repo>-wt/review-<pr>-<suffix>/` (same name, place and ref `refs/review/<pr>-<suffix>` as `reviewer.md`) before launching it as an Orca worker, because a worker needs its worktree when it starts. The reviewer still removes it, with its ref, when done. Without the encargado, D4 does not change. The accepted text above is not rewritten.

## Amendment (proposed) 2026-12-23 (#433)

By lautioliver/barrilete-kit#433, **proposed**: it takes effect when @lautioliver accepts it by merging its PR. Decided by the person on 2026-12-23 ([on the issue](https://github.com/lautioliver/barrilete-kit/issues/433#issuecomment-7999038210)).

One more kind of worktree, `<repo>-wt/ab-<rule>-<pr>-<with|without>/`, for the runs of the A/B of a rule (`learning.py ab`): a detached HEAD on the parent of the task PR's merge plus a setup commit, created by `ab spec` and removed by `ab read` or `ab discard`. It has no branch and no agent lock. The rule `worktrees-solo-en-el-modelo` of `barrilete-rules` does not list it yet.
