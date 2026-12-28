#!/usr/bin/env bash
# Installs the rotate-room-chat skill and the rules of the role in the home of an implementer or reviewer bot (#430, kit/ADR-011).
#
# Usage: install-role-bot.sh --role implementer|reviewer --home <bot home> [--project <name>] [--rules-url <git url>] [--memory-url <git url>] [--dry-run]
#   --role     the role of the bot: implementer or reviewer
#   --home     the bot's home, ~/.orca/bots/<name>/ (it has a bot.json)
#   --project  the name the bot's SOUL.md uses for the project (default: the folder name of the kit checkout this script lives in)
#   --rules-url  where `sync-rules` clones barrilete-rules from (default: https://github.com/<repo of rules.lock>.git); for tests and offline use
#   --memory-url  where `memory-index` clones the memory repo from (default: https://github.com/<repo of memory.lock>.git)
#   --dry-run  says what it would write and writes nothing
#
# What it writes, all inside the home, and nothing else (no guardrails hook, no other skill):
#   skills/rotate-room-chat/  a copy of .claude/skills/rotate-room-chat of the kit: how the bot rotates its room chat (#426).
#                          Orca links .claude/skills to skills/.
#   SOUL.md                a section between <!-- <role>:begin --> and <!-- <role>:end --> (project, never merge or publish; for the
#                          implementer, the first step of every worker spec, which fixes its branch as claude/<n>-…, #428) and,
#                          inside it, the rules of the role (kit/ADR-012 D7, #441): the block that
#                          `scripts/agents/sync-rules --role <role>` prints for the `rules.lock` of the kit checkout this script lives in
#                          (the `*` rules, those of the role and the checkout's own). What was there is kept; the section is
#                          replaced if it exists, so running it again is safe. Without .barrilete/rules.lock in the kit the section is
#                          written with no rules block (and a warning).
#   memory-repo/           only with a memory.lock: the project's folder of the memory repo (see Shared memory below).
#
# It all goes or none: if a step fails, what was in place before is put back. Exits: 64 usage, 65 SOUL.md is not a UTF-8 regular
# file or has the begin marker with no end marker after it, 66 the kit lacks rotate-room-chat or, with a rules.lock,
# scripts/agents/sync-rules, 67 sync-rules could not give the rules (bad lock, no network, a bad rule): nothing is written,
# 73 it could not write in the home (what was there is put back).
# (With a rules.lock, sync-rules clones barrilete-rules, also on --dry-run: it needs the network or a --rules-url.)
#
# Shared memory (kit/ADR-012 D7, D8, #443, #469): with a .barrilete/memory.lock in the kit checkout, `scripts/agents/memory-index` reads the
# memory repo at that SHA, with this machine's git credentials, and the section also gets the index of the project's facts (id,
# type and first line). Only the project's folder, with no history, is left in the home's memory-repo/, where the bot reads a whole
# fact; each run replaces it, unless it has local changes or commits (then it stops). A line of the index over 300 characters, or
# an index over 16 KiB, stops the installer with 67.
# Run it again after each PR that moves the lock (it needs the network or a --memory-url, also on --dry-run). Without memory.lock
# the section has no index (and a warning), and a memory-repo/ left by an earlier run is not touched.
# Exits: 66 memory.lock with no scripts/agents/memory-index, 67 memory-index could not give the index (nothing is written), 65 a
# memory-repo/ in the home with local work, or that memory-index did not make (move it by hand).
set -uo pipefail

usage() { echo "install-role-bot.sh: $1" >&2; sed -n '4p' "$0" | sed 's/^# //' >&2; exit 64; }

role="" home="" project="" dry=no rules_url="" memory_url=""
need() { [ "$1" -ge 2 ] && [ -n "$3" ] || usage "$2 needs a value"; }
while [ $# -gt 0 ]; do
  case "$1" in
    --role) need $# "$1" "${2:-}"; role=$2; shift 2 ;;
    --home) need $# "$1" "${2:-}"; home=$2; shift 2 ;;
    --project) need $# "$1" "${2:-}"; project=$2; shift 2 ;;
    --rules-url) need $# "$1" "${2:-}"; rules_url=$2; shift 2 ;;
    --memory-url) need $# "$1" "${2:-}"; memory_url=$2; shift 2 ;;
    --dry-run) dry=yes; shift ;;
    -h|--help) sed -n '2,38p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) usage "unknown argument $1" ;;
  esac
done
case "$role" in implementer|reviewer) ;; "") usage "--role is missing" ;; *) usage "--role is implementer or reviewer, not $role" ;; esac
[ -n "$home" ] || usage "--home is missing"

home_abs=$(cd "$home" 2>/dev/null && pwd -P) || usage "$home is not a folder"
[ -f "$home_abs/bot.json" ] || usage "$home_abs is not the home of an Orca bot (it has no bot.json)"

# The kit this script lives in: its top-level folder, and it has to be a main checkout (a worktree is deleted later).
kit=$(cd "$(dirname "$0")/../.." 2>/dev/null && pwd -P) || usage "cannot find the kit this script lives in"
top=$(git -C "$kit" rev-parse --show-toplevel 2>/dev/null) && [ "$(cd "$top" && pwd -P)" = "$kit" ] || usage "the kit this script lives in is not a git checkout"
gd=$(cd "$kit" && x=$(git rev-parse --git-dir) && cd "$x" && pwd -P) || usage "cannot read the kit's git dir"
cd_=$(cd "$kit" && x=$(git rev-parse --git-common-dir) && cd "$x" && pwd -P) || usage "cannot read the kit's git dir"
[ "$gd" = "$cd_" ] || usage "the kit this script lives in is not a main checkout (a worktree is deleted later): run it from the project's main checkout"
if [ ! -f "$kit/.claude/skills/rotate-room-chat/SKILL.md" ]; then
  echo "install-role-bot.sh: $kit has no .claude/skills/rotate-room-chat: the bot could not rotate its room chat (#426)." >&2; exit 66
fi

[ -n "$project" ] || project=$(basename "$kit")
case "$project" in *$'\n'*|*$'\r'*) usage "--project takes one line" ;; esac
case "$project$kit" in *"<!-- $role:"*) usage "--project and the kit's path cannot contain the markers of the SOUL.md section" ;; esac

# The rules of the role (kit/ADR-012 D7): the block sync-rules prints for the rules.lock of the kit, never a file of the machine.
# Without rules.lock there is no SHA to pin: no block. With it, any failure stops before anything is written.
export RULES_BLOCK=""
if [ -f "$kit/.barrilete/rules.lock" ]; then
  if [ ! -f "$kit/scripts/agents/sync-rules" ]; then
    echo "install-role-bot.sh: $kit has .barrilete/rules.lock and no scripts/agents/sync-rules: the bot's rules cannot be read." >&2; exit 66
  fi
  rules_args=(--root "$kit" --role "$role")
  [ -z "$rules_url" ] || rules_args+=(--url "$rules_url")
  RULES_BLOCK=$(python3 "$kit/scripts/agents/sync-rules" "${rules_args[@]}") || {
    echo "install-role-bot.sh: sync-rules could not give the rules of the role (see above): nothing was written." >&2; exit 67; }
else
  echo "install-role-bot.sh: warning: $kit has no .barrilete/rules.lock: the section is written with no rules block." >&2
fi

# The index of the project's shared memory (kit/ADR-012 D7, D8): memory-index copies the project's folder of the memory repo, at
# the SHA of memory.lock, into a temporary folder and prints the index; that copy is what ends up in the home's memory-repo/.
# Without memory.lock there is no index. With it, any failure stops before anything is written.
export MEMORY_BLOCK="" MEMORY_TMP=""
if [ -e "$kit/.barrilete/memory.lock" ] || [ -L "$kit/.barrilete/memory.lock" ]; then
  if [ ! -f "$kit/scripts/agents/memory-index" ]; then
    echo "install-role-bot.sh: $kit has .barrilete/memory.lock and no scripts/agents/memory-index: the shared memory cannot be read." >&2; exit 66
  fi
  # A memory-repo/ with local work, or that memory-index did not make, is never replaced.
  if [ -e "$home_abs/memory-repo" ] || [ -L "$home_abs/memory-repo" ]; then
    python3 "$kit/scripts/agents/memory-index" --check "$home_abs/memory-repo" || {
      echo "install-role-bot.sh: $home_abs/memory-repo is not replaced: move it by hand (keep what you need) and run this again. Nothing was written." >&2; exit 65; }
  fi
  MEMORY_TMP=$(mktemp -d "${TMPDIR:-/tmp}/bot-memory-XXXXXX") || { echo "install-role-bot.sh: could not create a temporary folder: nothing was written." >&2; exit 73; }
  # exec (below) drops these traps: from there on the Python step removes the folder.
  trap 'rm -rf "$MEMORY_TMP"' EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
  memory_args=(--root "$kit" --dest "$MEMORY_TMP/memory-repo" --shown-path "$home_abs/memory-repo")
  [ -z "$memory_url" ] || memory_args+=(--url "$memory_url")
  MEMORY_BLOCK=$(python3 "$kit/scripts/agents/memory-index" "${memory_args[@]}") || {
    rm -rf "$MEMORY_TMP"
    echo "install-role-bot.sh: memory-index could not give the index of the shared memory (see above): nothing was written." >&2; exit 67; }
else
  echo "install-role-bot.sh: warning: $kit has no .barrilete/memory.lock: the section is written with no memory index." >&2
fi

exec python3 - "$home_abs" "$kit" "$role" "$project" "$dry" <<'PY'
import atexit, os, shutil, sys, tempfile

home, kit, role, project, dry = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5] == "yes"
rules_block = os.environ.get("RULES_BLOCK", "").rstrip("\n")   # the role's rules (kit/ADR-012 D7), or "" with no rules.lock
memory_block = os.environ.get("MEMORY_BLOCK", "").rstrip("\n")   # the index of the shared memory, or "" with no memory.lock
memory_tmp = os.environ.get("MEMORY_TMP", "")   # where memory-index left the copy of the memory
memory_dst = os.path.join(home, "memory-repo")
if memory_tmp:
    atexit.register(shutil.rmtree, memory_tmp, ignore_errors=True)
BEGIN, END = f"<!-- {role}:begin -->", f"<!-- {role}:end -->"
rotate_src = os.path.join(kit, ".claude", "skills", "rotate-room-chat")   # to rotate the room chat (#426)
rotate_dst = os.path.join(home, "skills", "rotate-room-chat")
soul = os.path.join(home, "SOUL.md")


def fail(code, msg):
    print(f"install-role-bot.sh: {msg}", file=sys.stderr)
    sys.exit(code)


# The branch of a room worker (#428): Orca names the one of a worktree it creates, so the worker's spec has to fix it.
branch_step = [
    "Every worker spec I write to implement an issue `#<n>` gives this as its first step, before any code, in the worker's worktree:",
    "",
    "    .claude/skills/implement-issue/prepare.sh <n>",
    "",
    "with `--hotfix` for a hotfix and `--name <desc>` for a second PR of the issue. It leaves the worktree on the issue's branch,",
    "`claude/<n>-<description>` (or the project's variant with the type), whatever name Orca gave it. The worker checks that",
    "`git branch --show-current` is the branch it printed, after that step and again before opening the PR; if `prepare.sh` fails it asks",
    "me and does not work on Orca's branch. A worker that continues an open PR does not run it: it switches to that PR's branch first",
    "(`gh pr view <pr> --json headRefName -q .headRefName`) if its worktree is on another one, and asks me if it cannot.",
]

# SOUL.md: keep what was there, replace the section if it exists.
section = "\n".join([
    BEGIN,
    f"## {role.capitalize()}",
    "",
    f"I am the {role} bot of the project **{project}** (kit/ADR-011): I work on the issues and PRs of its room, I rotate my room chat",
    "with the `rotate-room-chat` skill when it gets heavy, and I never merge, approve or publish on a PR without a person's yes.",
    "This section is written by `scripts/agents/install-role-bot.sh`: run it again instead of editing it.",
    *(["", *branch_step] if role == "implementer" else []),
    *(["", rules_block] if rules_block else []),
    *(["", memory_block] if memory_block else []),
    END,
])
old = ""
if os.path.lexists(soul):
    if os.path.islink(soul) or not os.path.isfile(soul):
        fail(65, f"{soul} is not a regular file; fix it by hand, nothing was written")
    try:
        with open(soul, encoding="utf-8") as f:
            old = f.read()
    except UnicodeDecodeError:
        fail(65, f"{soul} is not UTF-8; fix it by hand, nothing was written")
    except OSError as e:
        fail(73, f"could not read {soul} ({e}); nothing was written")
# The section is the first BEGIN and the first END after it; a stray END before it is the person's text.
b = old.find(BEGIN)
e = old.find(END, b + len(BEGIN)) if b != -1 else -1
if b != -1 and e == -1:
    fail(65, f"{soul} has {BEGIN} with no {END} after it; fix it by hand, nothing was written")
update = b != -1
if update:
    soul_text = old[:b] + section + old[e + len(END):]
else:
    soul_text = old.rstrip("\n") + ("\n\n" if old.strip() else "") + section + "\n"

if dry:
    print(f"Would copy {rotate_src} to {rotate_dst}")
    print(f"Would {'update' if update else 'add'} the {role} section of {soul}" + (", with the rules block" if rules_block else ""))
    if rules_block:
        print(f"Would write the rules block ({rules_block.splitlines()[0].split()[2]}) inside it")
    if memory_block:
        print(f"Would copy the project's shared memory to {memory_dst} and write its index ({memory_block.splitlines()[0].split()[2]}) in the section")
    print("Dry run: nothing was written.")
    sys.exit(0)

made = []   # temporary paths to remove if something fails


def cleanup():
    for p in made:
        if os.path.isdir(p) and not os.path.islink(p):
            shutil.rmtree(p, ignore_errors=True)
        elif os.path.lexists(p):
            os.unlink(p)


def temp_file(target, text):
    d = os.path.dirname(target)
    os.makedirs(d, exist_ok=True)
    fd, p = tempfile.mkstemp(prefix=".role-bot-", dir=d)
    made.append(p)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    if os.path.exists(target):
        shutil.copymode(target, p)
    else:
        os.chmod(p, 0o644)
    return p


undo = []   # what to run, in reverse, to put back what was in place before


def rollback():
    for step in reversed(undo):
        try:
            step()
        except OSError as e:
            print(f"install-role-bot.sh: could not undo a step ({e}); check {home} by hand", file=sys.stderr)


def put(target, tmp):
    """Replaces target with tmp (a temporary file made by temp_file) and leaves how to undo it."""
    old_copy = temp_file(target, open(target, encoding="utf-8").read()) if os.path.exists(target) else None
    os.replace(tmp, target)
    made.remove(tmp)
    undo.append((lambda: os.replace(old_copy, target)) if old_copy else (lambda: os.unlink(target)))


try:
    # Everything is prepared first; then put in place, each step leaving how to undo it.
    os.makedirs(os.path.dirname(rotate_dst), exist_ok=True)
    rotate_tmp = tempfile.mkdtemp(prefix=".role-bot-", dir=os.path.dirname(rotate_dst))
    made.append(rotate_tmp)
    shutil.copytree(rotate_src, os.path.join(rotate_tmp, "rotate-room-chat"), symlinks=True)
    if memory_block:
        memory_new = tempfile.mkdtemp(prefix=".role-bot-", dir=home)
        made.append(memory_new)
        shutil.copytree(os.path.join(memory_tmp, "memory-repo"), os.path.join(memory_new, "memory-repo"), symlinks=True)
    soul_tmp = temp_file(soul, soul_text)
    if os.path.lexists(rotate_dst):
        old_rotate = os.path.join(rotate_tmp, "old")
        os.rename(rotate_dst, old_rotate)
        undo.append(lambda: os.rename(old_rotate, rotate_dst))
    os.rename(os.path.join(rotate_tmp, "rotate-room-chat"), rotate_dst)
    undo.append(lambda: shutil.rmtree(rotate_dst))
    if memory_block:
        if os.path.lexists(memory_dst):
            old_memory = os.path.join(memory_new, "old")
            os.rename(memory_dst, old_memory)
            undo.append(lambda: os.rename(old_memory, memory_dst))
        os.rename(os.path.join(memory_new, "memory-repo"), memory_dst)
        undo.append(lambda: shutil.rmtree(memory_dst))
    put(soul, soul_tmp)
except OSError as e:
    rollback()
    cleanup()
    fail(73, f"could not write in {home} ({e}); what was there before was put back")
cleanup()

print(f"Installed the {role} bot of {project} in {home}:")
print(f"  {rotate_dst}")
print(f"  {soul}: {role} section" + (", with the rules block" if rules_block else ""))
if memory_block:
    print(f"  {memory_dst}: the shared memory, at the SHA of memory.lock")
PY
