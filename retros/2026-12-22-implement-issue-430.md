---
skill: implement-issue
issue: 430
pr: 452
area: infra
paths: scripts/agents/install-role-bot.sh, scripts/agents/test-install-role-bot.sh, profiles/small/DELETE, docs/agents-map.json
date: 2026-12-22
skill_sha: 5cd3e5780146f363dd0735a3ce627c26a2e5de58
model: sonnet
role: implementer
agent_sha: ec9905b0b2ccc515993377b8b1d066ccc4f130be
---
**Deviations:** I rewrote the red commit and force-pushed (with lease) my own new PR branch, because pr-metadata needs the failing case names to exist literally at the red commit and I had built the ids in a loop (`$ROL`), which the tap lint also rejects. I should have run `test-tap.sh` before the red commit.
**Decisions not covered:** whether the stub for a red commit can exit 1 (no: `tap_run` bails out on 1/2 and red.sh rejects it; exit 3 works). Asked the person the scope of the installer, as the task said.
**What the review found:** `/code-review` found the README without `install-role-bot.sh` and a `--help` cut off by one line (fixed). CI (not the local verify) found that `profiles/small/DELETE` must list every new installer and its test, or `test-init.sh` fails in the small profile.
**Proposal:** implement-issue could say that a new `install-*.sh`/`test-install-*.sh` needs its entry in `profiles/small/DELETE` and that case ids of `tap_check` are literal from the red commit on.
