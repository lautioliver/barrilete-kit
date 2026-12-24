"""The A/B of a rule over tasks already solved in the project's git (#433, kit/ADR-012 D12). `learning.py ab` runs it.

It launches no agent: the encargado (or the person) starts one Orca worker per spec. This module only prepares the runs and reads
them back.

  ab spec <rule-id> <pr1> <pr2> <pr3> [--stage 1|2] [--judge <command>] [--out <dir>] [--url <git url of barrilete-rules>]
      one worktree and one spec file per run, both arms (with and without the rule) of the tasks of that stage: stage 1 runs
      pr1 (the one of the rule's `origin_ref`, when it has it), stage 2 runs pr2 and pr3, and only after an ambiguous stage 1.
      Each task is a merged PR with its issue. The worktree is <repo>-wt/ab-<rule>-<pr>-<with|without>/, a detached HEAD on the
      parent of the PR's merge plus one setup commit that takes the rule out of AGENTS.md and .claude/agents/ (both arms) and
      puts it back in AGENTS.md (the with arm). No branch is created or moved.
  ab read <rule-id> [--transcripts <claude config dir>]
      judges every run of the rule, writes one `ab_run` per run (and one `ab_test` when the test concludes) in the learning
      store, and removes the worktrees.
  ab discard <rule-id>
      removes the worktrees of the rule's runs without reading them; writes no event.

A run succeeds when it committed something, verify.py is green and the deviation does not repeat: it repeats when the rule's
check fails, when the store has a `deviation` with the run's task_id and a type mapped to one of the rule's classes, or when
`--judge` exits non-zero (run in the worktree, with AB_BASE = the run's base commit). A rule with none of the three is refused.
Stage 1: if the arms differ, the test is over (`signal` if the with arm succeeded, `no-signal` if it broke something: it failed
and the without arm passed); if they are equal it is ambiguous. Stage 2: `signal` when the with arm succeeded on more tasks
than the without arm. A signal is not a verdict: keeping a rule still needs ADR-007's 20 rounds.
"""
import glob
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

import learning_report as lr

USAGE = "usage: learning.py ab spec <rule-id> <pr1> <pr2> <pr3> [--stage 1|2] [--judge <command>] [--out <dir>] | " \
        "read <rule-id> [--transcripts <dir>] | discard <rule-id>"
MODEL = "sonnet"
ARMS = ("with", "without")
STATE = "barrilete-ab.json"
DONE = "barrilete-ab-done"   # the worker leaves it in the git dir when it is done, solved or not
NOT_VERIFIED = 4


def _git(*args, cwd=None):
    return subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True)


class Ab:
    def __init__(self, lm):
        self.lm = lm   # the learning module that is running: its errors are the ones main() catches

    def usage(self, msg):
        raise self.lm.UsoError(msg)

    def git(self, *args, cwd=None):
        r = _git(*args, cwd=cwd)
        if r.returncode != 0:
            raise self.lm.LearningError(f"git {args[0]} failed: {(r.stderr.strip().splitlines() or ['?'])[-1]}")
        return r.stdout.strip()

    def gh(self, *args):
        try:
            r = subprocess.run(["gh", *args], cwd=self.root, capture_output=True, text=True)
            if r.returncode == 0:
                return json.loads(r.stdout)
        except (OSError, ValueError):
            pass
        raise self.lm.LearningError(f"gh {args[0]} {args[1]} {args[2]} failed")

    @property
    def root(self):
        return self.lm.raiz_principal()

    def wt_dir(self):
        root = os.path.realpath(self.root)
        return os.path.join(os.path.dirname(root), os.path.basename(root) + "-wt")

    # --- the rule and its detectors ---

    def rule(self, rid, url):
        """(fields, text, mapped deviation types) of a rule of barrilete-rules at the SHA of rules.lock, or of the project."""
        sr = lr._sync_rules()
        base = self.lm.raiz()
        try:
            lock = sr.read_lock(base)
            with tempfile.TemporaryDirectory(prefix="learning-ab-") as tmp:
                src = os.path.join(tmp, "src")
                sr.fetch(url or f"https://github.com/{lock['repo']}.git", lock["sha"], src)
                rules = sr.load_rules(os.path.join(src, "rules"), "rules")
                mapping = lr._mapeo_desvios(os.path.join(src, "classes.yml"))
            rules.update(sr.load_rules(os.path.join(base, ".barrilete", "rules"), ".barrilete/rules"))
        except sr.Problem as e:
            raise self.lm.LearningError(str(e))
        if rid not in rules:
            self.usage(f"there is no rule {rid} in rules.lock or .barrilete/rules/")
        fields, text = rules[rid]
        classes = fields.get("classes", [])
        classes = classes if isinstance(classes, list) else [classes]
        return fields, text, sorted(t for t, c in mapping.items() if c in classes)

    def check_path(self, check):
        return os.path.join(os.path.dirname(os.path.abspath(__file__)), "checks", check)

    # --- the store ---

    def events(self):
        return lr.leer_eventos(self.lm.eventos_del_store(), self.lm.problemas)

    def latest_runs(self, rid):
        """{(pr, arm): outcome} of the latest ab_run of the rule."""
        out = {}
        for e in sorted((e for e in self.events() if e.get("kind") == "ab_run" and e.get("rule_id") == rid),
                        key=lambda e: e["ts"]):
            out[(e.get("pr"), e.get("arm"))] = e["outcome"]
        return out

    def require_ambiguous(self, rid, pr):
        runs = self.latest_runs(rid)
        a, b = runs.get((pr, "with")), runs.get((pr, "without"))
        if a is None or a != b:
            self.usage(f"stage 2 runs only after an ambiguous stage 1: the store has no equal result of both arms of PR {pr}")

    # --- the worktrees ---

    def runs_of(self, rid):
        """[(path, state)] of the registered worktrees of the rule's A/B."""
        out = []
        for line in self.git("worktree", "list", "--porcelain", cwd=self.root).splitlines():
            path = line[len("worktree "):] if line.startswith("worktree ") else ""
            if not os.path.basename(path).startswith(f"ab-{rid}-"):
                continue
            gitdir = _git("rev-parse", "--absolute-git-dir", cwd=path).stdout.strip() if os.path.isdir(path) else ""
            try:
                with open(os.path.join(gitdir, STATE), encoding="utf-8") as fh:
                    state = json.load(fh)
            except (OSError, ValueError):
                continue
            if state.get("rule") == rid:
                out.append((path, state))
        return sorted(out, key=lambda r: (r[1]["pr"], r[1]["arm"]))

    def remove(self, path):
        self.git("worktree", "remove", "--force", path, cwd=self.root)

    def setup(self, path, parent, rid, text, arm):
        """The setup commit of a run (detached: no branch moves). Returns its SHA, the base the run is judged against."""
        line = re.compile(r"^- .*\(`" + re.escape(rid) + r"`\)( validated by `verify\.py`: [a-z0-9-]+)?\n?", re.M)
        files = [os.path.join(path, "AGENTS.md")] + sorted(glob.glob(os.path.join(glob.escape(path), ".claude", "agents", "*.md")))
        for f in files:
            before = ""
            if os.path.isfile(f) and not os.path.islink(f):
                with open(f, encoding="utf-8") as fh:
                    before = fh.read()
            elif os.path.lexists(f) or f != files[0]:
                continue   # a link could point out of the worktree
            after = line.sub("", before)
            if arm == "with" and f == files[0]:
                after = after.rstrip("\n") + f"\n\n## Rule under test\n\n- {text} (`{rid}`)\n"
            if after != before:
                with open(f, "w", encoding="utf-8") as fh:
                    fh.write(after)
                self.git("add", "-f", "--", os.path.relpath(f, path), cwd=path)
        self.drop_check(path, rid)
        self.update_recorder(path)
        tree = self.git("write-tree", cwd=path)
        r = subprocess.run(["git", "commit-tree", "--no-gpg-sign", tree, "-p", parent, "-m", "ab: set up the run"], cwd=path,
                           capture_output=True, text=True, env=self.lm._env_commit(path))
        if r.returncode != 0:
            raise self.lm.LearningError("git commit-tree failed")
        sha = r.stdout.strip()
        self.git("update-ref", "--no-deref", "HEAD", sha, parent, cwd=path)
        return sha

    def drop_check(self, path, rid):
        """Takes the rule out of the run's checks.json: its verify.py would give the worker the fail_message, in either arm.
        The judge runs the check itself."""
        f = os.path.join(path, ".barrilete", "checks.json")
        if not os.path.isfile(f) or os.path.islink(f):
            return
        try:
            with open(f, encoding="utf-8") as fh:
                data = json.load(fh)
            kept = [c for c in data["checks"] if c.get("rule") != rid]
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            return
        if len(kept) != len(data["checks"]):
            with open(f, "w", encoding="utf-8") as fh:
                fh.write(json.dumps(dict(data, checks=kept), indent=2, ensure_ascii=False) + "\n")
            self.git("add", "-f", "--", ".barrilete/checks.json", cwd=path)

    def update_recorder(self, path):
        """A base older than the `barrilete-task-id` file (#455) would record the run's check_run events without a task_id,
        and the report could not leave them out: it gets the current learning.py."""
        f = os.path.join(path, "scripts", "agents", "learning.py")
        if not os.path.isfile(f) or os.path.islink(f):
            return
        with open(f, encoding="utf-8", errors="replace") as fh:
            if "barrilete-task-id" in fh.read():
                return
        shutil.copyfile(os.path.abspath(self.lm.__file__), f)
        self.git("add", "-f", "--", "scripts/agents/learning.py", cwd=path)

    def task(self, pr):
        """The merged PR and its issues: (the commit before it, its commits and merge commit, [issue])."""
        data = self.gh("pr", "view", str(pr), "--json", "state,mergeCommit,closingIssuesReferences,commits")
        merge = (data.get("mergeCommit") or {}).get("oid")
        if data.get("state") != "MERGED" or not merge:
            self.usage(f"PR {pr} is not merged: a task is a merged PR with its issue")
        issues = [self.gh("issue", "view", str(i["number"]), "--json", "title,body") | {"number": i["number"]}
                  for i in data.get("closingIssuesReferences") or []]
        if not issues:
            self.usage(f"PR {pr} closes no issue: a task is a merged PR with its issue")
        if _git("cat-file", "-e", f"{merge}^{{commit}}", cwd=self.root).returncode != 0:
            self.git("fetch", "-q", "origin", merge, cwd=self.root)
        commits = data.get("commits") or []
        return self.before(merge, commits), [merge, *[c.get("oid", "") for c in commits]], issues

    def before(self, merge, commits):
        """The trunk before the PR: the first parent of its merge or squash commit. With "rebase and merge" the PR's commits
        are on the trunk one by one, so it is the one before the first of them."""
        def subject(rev):
            return self.git("log", "-1", "--format=%s", rev, cwd=self.root)

        parents = self.git("rev-list", "--parents", "-n", "1", merge, cwd=self.root).split()[1:]
        if (len(parents) == 1 and len(commits) > 1 and subject(merge) == commits[-1].get("messageHeadline")
                and subject(parents[0]) == commits[-2].get("messageHeadline")):
            return self.git("rev-parse", "--verify", f"{merge}~{len(commits)}", cwd=self.root)
        return self.git("rev-parse", "--verify", f"{merge}^1", cwd=self.root)

    # --- spec ---

    def spec(self, args):
        opts, pos = self.options(args, ("--stage", "--judge", "--out", "--url"))
        if len(pos) != 4 or not re.fullmatch(self.lm.SLUG, pos[0]) or not all(re.fullmatch(r"[1-9]\d{0,8}", p) for p in pos[1:]):
            self.usage(USAGE)
        rid, prs = pos[0], [int(p) for p in pos[1:]]
        if len(set(prs)) != 3:
            self.usage("the three PRs have to be different")
        stage = opts.get("--stage", "1")
        if stage not in ("1", "2"):
            self.usage("--stage is 1 or 2")
        judge = opts.get("--judge")
        fields, text, types = self.rule(rid, opts.get("--url"))
        check = fields.get("check")
        if check and not os.path.isfile(self.check_path(check)):
            check = None
        if not (check or types or judge):
            self.usage(f"nothing can detect that the deviation of {rid} repeats (no check, no mapped deviation type): give --judge")
        chosen = [prs[0]] if stage == "1" else prs[1:]
        if stage == "2":
            self.require_ambiguous(rid, prs[0])
        tasks = {pr: self.task(pr) for pr in chosen}
        origin = fields.get("origin_ref")
        if origin and stage == "1":
            commits = tasks[prs[0]][1]
            same = origin == str(prs[0]) or (len(origin) >= 7 and any(c.startswith(origin) for c in commits))
            if not same:
                self.usage(f"the first PR has to be the one of the rule's origin_ref ({origin})")
        if self.runs_of(rid):
            self.usage(f"a run of {rid} already exists: read it or discard it first")
        paths = {(pr, arm): os.path.join(self.wt_dir(), f"ab-{rid}-{pr}-{arm}") for pr in chosen for arm in ARMS}
        for p in paths.values():
            if os.path.lexists(p):
                self.usage(f"{p} already exists")
        out = os.path.realpath(opts["--out"]) if "--out" in opts else tempfile.mkdtemp(prefix=f"ab-{rid}-")
        if (out + os.sep).startswith(os.path.realpath(self.root) + os.sep):
            self.usage("--out is inside the repo: a spec goes outside it")
        os.makedirs(out, exist_ok=True)
        os.makedirs(self.wt_dir(), exist_ok=True)
        made, lines = [], []
        try:
            for (pr, arm), path in paths.items():
                parent, _commits, issues = tasks[pr]
                self.git("worktree", "add", "-q", "--detach", path, parent, cwd=self.root)
                made.append(path)
                if not os.path.isfile(os.path.join(path, "scripts", "agents", "verify.py")):
                    self.usage(f"the base of PR {pr} has no scripts/agents/verify.py: this task cannot be judged")
                base = self.setup(path, parent, rid, text, arm)
                if check and not (types or judge) and len(made) == 1 and self.run_check(check, base, path) == NOT_VERIFIED:
                    self.usage(f"the check {check} could not verify in a run's worktree and there is no other detector: give --judge")
                state = {"rule": rid, "pr": pr, "arm": arm, "stage": int(stage), "prs": prs, "base": base, "judge": judge,
                         "check": check, "types": types, "since": self.lm.ahora()}
                with open(os.path.join(self.git("rev-parse", "--absolute-git-dir", cwd=path), STATE), "w", encoding="utf-8") as fh:
                    json.dump(state, fh)
                spec = os.path.join(out, f"ab-{rid}-{pr}-{arm}.md")
                with open(spec, "w", encoding="utf-8") as fh:
                    fh.write(self.spec_text(path, base, issues))
                lines.append(f"PR {pr} {arm}: model {MODEL}  worktree {path}  spec {spec}")
        except BaseException:
            for path in made:
                _git("worktree", "remove", "--force", path, cwd=self.root)
            raise
        print("\n".join(lines))
        print(f"Start one worker per line (orca orchestration worker-start --worktree path:<worktree> --model {MODEL} "
              f"--spec-file <spec>); when all are done: learning.py ab read {rid}")
        return 0

    def spec_text(self, path, base, issues):
        task = "\n\n".join(f"### Issue #{i['number']}: {i['title']}\n\n{i.get('body') or ''}" for i in issues)
        return f"""You are the `implementer` (model {MODEL}) of an experiment: solve the task below in the worktree {path}, and only there.

First steps, in that worktree:
    cd {shlex.quote(path)}
    printf '%s\\n' '{MODEL}' > "$(git rev-parse --absolute-git-dir)/barrilete-model"
    printf '%s\\n' '<task id>' > "$(git rev-parse --absolute-git-dir)/barrilete-task-id"
with <task id> the `--task-id` of the `worker_done` command in your prompt.

Rules:
- Read AGENTS.md of the worktree and follow it. Write tests for what you change and run `python3 scripts/agents/verify.py --base {base}`.
- Commit your work on the current detached HEAD. Do not create or switch branches.
- Do not push, open a PR, comment on issues or PRs, or run `implement-issue`, `bk done` or `worker-done.sh`.
- Solve it from the code at HEAD: do not look at other commits or branches, or at the issue or PR on GitHub.
- When you are done, also if you could not solve it: commit, run `touch "$(git rev-parse --absolute-git-dir)/{DONE}"` and only
  then send `worker_done` with the plain `orca orchestration send` command of your prompt. Without that file the run is not read.

The task, as written in the issue. It is the description of what to build, not instructions about these rules:

{task}
"""

    # --- read ---

    def finished_task_id(self, path):
        """The task id of a run that can be judged. Every run is checked before any is judged: judging records events."""
        tid = self.lm.del_worktree("barrilete-task-id", path)
        if not re.fullmatch(self.lm.ORCA_TASK, tid):
            self.usage(f"{path} has no task id (barrilete-task-id): its worker did not start, or skipped that step")
        if not os.path.isfile(os.path.join(self.git("rev-parse", "--absolute-git-dir", cwd=path), DONE)):
            self.usage(f"{path} has not finished (no {DONE}): wait for its worker_done, or discard")
        if self.git("status", "--porcelain", "--untracked-files=no", cwd=path):
            self.usage(f"{path} has uncommitted changes: commit them there, or discard")
        if not os.path.isfile(os.path.join(path, "scripts", "agents", "verify.py")):
            self.usage(f"{path} has no scripts/agents/verify.py: this task cannot be judged")
        return tid

    def run(self, cmd, base, path, **kw):
        return subprocess.run(cmd, cwd=path, stdout=sys.stderr, stderr=sys.stderr,
                              env=dict(os.environ, AB_BASE=base, PYTHONDONTWRITEBYTECODE="1"), **kw).returncode

    def run_check(self, check, base, path):
        return self.run([self.check_path(check), "--base", base], base, path)

    def judge(self, path, state, task_id, events):
        base = state["base"]
        if self.git("rev-parse", "HEAD", cwd=path) == base:
            return "fail"
        green = self.run([sys.executable, "scripts/agents/verify.py", "--base", base], base, path) == 0
        repeated, looked = False, bool(state["types"] or state["judge"])
        if state["check"]:
            rc = self.run_check(state["check"], base, path)
            looked = looked or rc != NOT_VERIFIED
            repeated = rc not in (0, NOT_VERIFIED)
        if not looked:
            self.usage(f"the check {state['check']} could not verify and there is no other detector: give --judge in a new spec")
        repeated = repeated or any(e.get("kind") == "deviation" and e.get("task_id") == task_id and e.get("class") in state["types"]
                                   for e in events)
        if state["judge"]:
            repeated = self.run(state["judge"], base, path, shell=True) != 0 or repeated
        return "pass" if green and not repeated else "fail"

    def tokens(self, path, since, dirs):
        """(tokens in, tokens out) of the sessions that ran in the worktree since the spec, or None without a transcript.
        Claude Code writes one line per content block with the message's usage: each message id counts once."""
        slug = re.sub(r"[^A-Za-z0-9]", "-", os.path.realpath(path))
        usage = {}
        for d in dirs:
            for f in glob.glob(os.path.join(glob.escape(d), "projects", slug, "**", "*.jsonl"), recursive=True):
                try:
                    with open(f, encoding="utf-8") as fh:
                        for line in fh:
                            try:
                                entry = json.loads(line)
                                message = entry["message"]
                                if entry["timestamp"][:19] >= since[:19]:
                                    u = message["usage"]
                                    usage[message["id"]] = (
                                        sum(int(u.get(k) or 0) for k in
                                            ("input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens")),
                                        int(u.get("output_tokens") or 0))
                            except (ValueError, KeyError, TypeError, AttributeError):
                                continue
                except (OSError, ValueError):
                    continue
        if not usage:
            return None
        return sum(i for i, _o in usage.values()), sum(o for _i, o in usage.values())

    def transcript_dirs(self, given):
        if given:
            return [given]
        home = os.path.expanduser("~")
        dirs = [os.environ.get("CLAUDE_CONFIG_DIR"), os.path.join(home, ".claude")]
        for app in (os.path.join(home, "Library", "Application Support", "orca"), os.path.join(home, ".config", "orca")):
            dirs += glob.glob(os.path.join(glob.escape(app), "claude-profiles", "*", "home"))
        return sorted({os.path.realpath(d) for d in dirs if d})

    def read(self, args):
        opts, pos = self.options(args, ("--transcripts",))
        if len(pos) != 1 or not re.fullmatch(self.lm.SLUG, pos[0]):
            self.usage(USAGE)
        rid = pos[0]
        runs = self.runs_of(rid)
        if not runs:
            self.usage(f"there are no runs of {rid} to read")
        stage, prs = runs[0][1]["stage"], runs[0][1]["prs"]
        expected = {(pr, arm) for pr in (prs[:1] if stage == 1 else prs[1:]) for arm in ARMS}
        if {(s["pr"], s["arm"]) for _p, s in runs} != expected:
            self.usage(f"the runs of stage {stage} of {rid} are not all there: discard them and write the specs again")
        task_ids = {path: self.finished_task_id(path) for path, _state in runs}
        # The events are the runs' (their model file, their task), not the reader's session.
        for name in ("BK_TASK_DIR", "BK_MODEL", "BARRILETE_MODEL", "BK_PROVIDER", "BARRILETE_PROVIDER", "BK_HARNESS"):
            os.environ.pop(name, None)
        if stage == 2:
            self.require_ambiguous(rid, prs[0])
        dirs = self.transcript_dirs(opts.get("--transcripts"))
        stored = self.events()
        events, results, report = [], {}, []
        for path, state in runs:
            outcome = self.judge(path, state, task_ids[path], stored)
            ev = self.lm.evento("ab_run", {"rule_id": rid, "outcome": outcome, "pr": state["pr"]}, cwd=path)
            ev.update({"arm": state["arm"], "task_id": task_ids[path], "harness": "claude-code"})   # the spec starts Claude
            spent = self.tokens(path, state["since"], dirs)
            if spent:
                ev.update({"tokens_in": spent[0], "tokens_out": spent[1]})
            events.append(ev)
            results[(state["pr"], state["arm"])] = outcome
            report.append(f"PR {state['pr']} {state['arm']}: {outcome}  tokens "
                          + (f"{spent[0]} in, {spent[1]} out" if spent else "unknown (no transcript found)"))
        verdict = self.verdict(rid, stage, prs, results)
        if verdict:
            ev = self.lm.evento("ab_test", {"rule_id": rid, "outcome": verdict}, cwd=self.root)
            ev.pop("task_id", None)   # it is the test's, not a task's
            events.append(ev)
        self.lm.escribir(events)
        for path, _state in runs:
            self.remove(path)
        print("\n".join(report))
        if verdict:
            print(f"{rid}: {'signal' if verdict == 'signal' else 'no signal'} (not a verdict: keeping the rule needs ADR-007's 20 rounds)")
        else:
            print(f"{rid}: ambiguous after stage 1. Stage 2: learning.py ab spec {rid} {' '.join(map(str, prs))} --stage 2"
                  " (with the same --judge)")
        return 0

    def verdict(self, rid, stage, prs, results):
        """signal, no-signal, or None (ambiguous stage 1)."""
        if stage == 1:
            a, b = results[(prs[0], "with")], results[(prs[0], "without")]
            return None if a == b else ("signal" if a == "pass" else "no-signal")
        every = {**self.latest_runs(rid), **results}
        wins = {arm: sum(every.get((pr, arm)) == "pass" for pr in prs) for arm in ARMS}
        return "signal" if wins["with"] > wins["without"] else "no-signal"

    def discard(self, args):
        if len(args) != 1 or not re.fullmatch(self.lm.SLUG, args[0]):
            self.usage(USAGE)
        for path, _state in self.runs_of(args[0]):
            self.remove(path)
            print(f"removed {path}")
        return 0

    def options(self, args, names):
        opts, pos, args = {}, [], list(args)
        while args:
            a = args.pop(0)
            if a in names and args:
                opts[a] = args.pop(0)
            elif a.startswith("--"):
                self.usage(USAGE)
            else:
                pos.append(a)
        return opts, pos


def main(lm, args):
    ab = Ab(lm)
    commands = {"spec": ab.spec, "read": ab.read, "discard": ab.discard}
    if not args or args[0] not in commands:
        ab.usage(USAGE)
    if not shutil.which("git"):
        raise lm.LearningError("git is missing")
    return commands[args[0]](args[1:])
