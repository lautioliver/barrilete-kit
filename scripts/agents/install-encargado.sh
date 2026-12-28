#!/usr/bin/env bash
# Installs the encargado in the home of an Orca bot (kit/ADR-009 D7, D9, #394).
#
# Usage: install-encargado.sh --home <bot home> --root <project main checkout> [--project <name>] [--coordinador <bot name>] [--rules-url <git url>] [--memory-url <git url>] [--dry-run]
#   --home     the bot's home, ~/.orca/bots/<name>/ (it has a bot.json)
#   --root     the project's main checkout, the one the encargado works from (not a worktree)
#   --project  the name the bot's SOUL.md uses for the project (default: the folder name of --root)
#   --coordinador  the name of the Orca bot that is this project's coordinador (kit/ADR-010): it is written to
#              coordinador.txt in the home, and it is the only sender whose quoted «yes» the encargado accepts (section 5
#              of its skill). Without the flag the file is left as it is; with no file the encargado accepts no relayed «yes».
#   --rules-url  where `sync-rules` clones barrilete-rules from (default: https://github.com/<repo of rules.lock>.git); for tests and offline use
#   --memory-url  where `memory-index` clones the memory repo from (default: https://github.com/<repo of memory.lock>.git)
#   --dry-run  says what it would write and writes nothing
#
# What it writes, all inside the home, and nothing else:
#   .claude/settings.json  the PreToolUse hook of the kit's guardrails (scripts/agents/guardrails.py), with the
#                          absolute path in --root. It fails closed: if guardrails.py is missing, or it ends with
#                          anything other than 0 or 2, the command is blocked (exit 2). The rest of the file is kept;
#                          a hook it wrote before is replaced, not repeated.
#   skills/encargado/      a copy of --root/.claude/skills/encargado (Orca links .claude/skills to skills/).
#   skills/rotate-room-chat/  a copy of --root/.claude/skills/rotate-room-chat: how the bot rotates its room chat (#426).
#   SOUL.md                a section between <!-- encargado:begin --> and <!-- encargado:end --> (project, checkout,
#                          the skill, never merge) and, inside it, the rules of the role (kit/ADR-012 D7, #441): the block that
#                          `scripts/agents/sync-rules --role encargado` prints for the `rules.lock` of --root (the `*` rules, those of
#                          the role and the project's own). What was there is kept; the section is replaced, not repeated, so
#                          running it again after a PR that moves the lock updates the block. Without .barrilete/rules.lock in --root
#                          the section is written with no rules block (and a warning): there is no SHA to pin.
#   coordinador.txt       only with --coordinador: the bot's name, one line.
#   memory-repo/           only with a memory.lock: the project's folder of the memory repo (see Shared memory below).
# It never touches AGENTS.md, CLAUDE.md or bot.json: Orca rewrites them.
#
# Everything is prepared in temporary files first and then put in place, settings.json first: if settings.json
# cannot be written, nothing is installed (D9: the skill does not go without its guardrails). If a later step
# fails, the steps already done are undone.
#
# Exit: 0 installed (or dry run), 64 usage (not a bot home, not a main checkout), 65 the home's settings.json is
# not a JSON object, or its SOUL.md is not a UTF-8 regular file or has the begin marker with no end marker after
# it, 66 --root lacks the skill, rotate-room-chat or guardrails.py (a --small project has no encargado) or, with a rules.lock,
# scripts/agents/sync-rules, 67 sync-rules could not give the rules (bad lock, no network, a bad rule): nothing is written (it fails
# closed), 73 something in the home could not be written (what was there is put back).
# (With a rules.lock, sync-rules clones barrilete-rules, also on --dry-run: it needs the network or a --rules-url.)
#
# Shared memory (kit/ADR-012 D7, D8, #443, #469): with a .barrilete/memory.lock in --root, `scripts/agents/memory-index` reads the
# memory repo at that SHA, with this machine's git credentials, and the section also gets the index of the project's facts (id,
# type and first line). Only the project's folder, with no history, is left in the home's memory-repo/, where the bot reads a whole
# fact; each run replaces it, unless it has local changes or commits (then it stops). A line of the index over 300 characters, or
# an index over 16 KiB, stops the installer with 67.
# Run it again after each PR that moves the lock (it needs the network or a --memory-url, also on --dry-run). Without memory.lock
# the section has no index (and a warning), and a memory-repo/ left by an earlier run is not touched.
# Exits: 66 memory.lock with no scripts/agents/memory-index, 67 memory-index could not give the index (nothing is written), 65 a
# memory-repo/ in the home with local work, or that memory-index did not make (move it by hand).
set -uo pipefail

usage() { echo "install-encargado.sh: $1" >&2; sed -n '4p' "$0" | sed 's/^# //' >&2; exit 64; }

home="" root="" project="" coord="" dry=no rules_url="" memory_url=""
while [ $# -gt 0 ]; do
  case "$1" in
    --home) [ $# -ge 2 ] && [ -n "$2" ] || usage "--home needs a folder"; home=$2; shift 2 ;;
    --root) [ $# -ge 2 ] && [ -n "$2" ] || usage "--root needs a folder"; root=$2; shift 2 ;;
    --project) [ $# -ge 2 ] && [ -n "$2" ] || usage "--project needs a name"; project=$2; shift 2 ;;
    --coordinador) [ $# -ge 2 ] && [ -n "$2" ] || usage "--coordinador needs the name of the bot"; coord=$2; shift 2 ;;
    --rules-url) [ $# -ge 2 ] && [ -n "$2" ] || usage "--rules-url needs a git URL or a path"; rules_url=$2; shift 2 ;;
    --memory-url) [ $# -ge 2 ] && [ -n "$2" ] || usage "--memory-url needs a git URL or a path"; memory_url=$2; shift 2 ;;
    --dry-run) dry=yes; shift ;;
    -h|--help) sed -n '2,51p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) usage "unknown argument $1" ;;
  esac
done
[ -n "$home" ] || usage "--home is missing"
[ -n "$root" ] || usage "--root is missing"

home_abs=$(cd "$home" 2>/dev/null && pwd -P) || usage "$home is not a folder"
[ -f "$home_abs/bot.json" ] || usage "$home_abs is not the home of an Orca bot (it has no bot.json)"
root_abs=$(cd "$root" 2>/dev/null && pwd -P) || usage "$root is not a folder"
top=$(git -C "$root_abs" rev-parse --show-toplevel 2>/dev/null) || usage "$root_abs is not a git checkout"
top=$(cd "$top" && pwd -P)
[ "$top" = "$root_abs" ] || usage "$root_abs is not the top of its checkout ($top is)"
git_dir=$(cd "$root_abs" && d=$(git rev-parse --git-dir) && cd "$d" && pwd -P) || usage "could not read the git dir of $root_abs"
common_dir=$(cd "$root_abs" && d=$(git rev-parse --git-common-dir) && cd "$d" && pwd -P) || usage "could not read the git dir of $root_abs"
[ -n "$git_dir" ] && [ "$git_dir" = "$common_dir" ] || usage "$root_abs is a worktree: pass the project's main checkout"
[ -n "$project" ] || project=$(basename "$root_abs")
case "$project$root_abs" in *$'\n'*|*$'\r'*) usage "--project and --root take one line" ;; esac
case "$coord" in *$'\n'*|*$'\r'*|*$'\t'*) usage "--coordinador takes one line with no tab" ;; esac
if [ -n "$coord" ]; then
  # Los espacios de los extremos no son parte del nombre: con ellos nunca coincidiría con el `from` de Orca.
  coord=${coord#"${coord%%[![:space:]]*}"}; coord=${coord%"${coord##*[![:space:]]}"}
  [ -n "$coord" ] || usage "--coordinador needs the name of the bot (it is only spaces)"
fi
case "$project$root_abs" in *"<!-- encargado:"*) usage "--project and --root cannot contain the markers of the SOUL.md section" ;; esac

if [ ! -f "$root_abs/.claude/skills/encargado/SKILL.md" ]; then
  echo "install-encargado.sh: $root_abs has no .claude/skills/encargado (a --small project does not install it)." >&2; exit 66
fi
if [ ! -f "$root_abs/.claude/skills/rotate-room-chat/SKILL.md" ]; then
  echo "install-encargado.sh: $root_abs has no .claude/skills/rotate-room-chat: the bot could not rotate its room chat (#426)." >&2; exit 66
fi
if [ ! -f "$root_abs/scripts/agents/guardrails.py" ]; then
  echo "install-encargado.sh: $root_abs has no scripts/agents/guardrails.py: the bot would have no guardrails." >&2; exit 66
fi

# The rules of the role (kit/ADR-012 D7): the block sync-rules prints for the rules.lock of --root, never a file of the machine.
# Without rules.lock there is no SHA to pin: no block. With it, any failure stops before anything is written.
export RULES_BLOCK=""
if [ -f "$root_abs/.barrilete/rules.lock" ]; then
  if [ ! -f "$root_abs/scripts/agents/sync-rules" ]; then
    echo "install-encargado.sh: $root_abs has .barrilete/rules.lock and no scripts/agents/sync-rules: the bot's rules cannot be read." >&2; exit 66
  fi
  rules_args=(--root "$root_abs" --role encargado)
  [ -z "$rules_url" ] || rules_args+=(--url "$rules_url")
  RULES_BLOCK=$(python3 "$root_abs/scripts/agents/sync-rules" "${rules_args[@]}") || {
    echo "install-encargado.sh: sync-rules could not give the rules of the role (see above): nothing was written." >&2; exit 67; }
else
  echo "install-encargado.sh: warning: $root_abs has no .barrilete/rules.lock: the section is written with no rules block." >&2
fi

# The index of the project's shared memory (kit/ADR-012 D7, D8): memory-index copies the project's folder of the memory repo, at
# the SHA of memory.lock, into a temporary folder and prints the index; that copy is what ends up in the home's memory-repo/.
# Without memory.lock there is no index. With it, any failure stops before anything is written.
export MEMORY_BLOCK="" MEMORY_TMP=""
if [ -e "$root_abs/.barrilete/memory.lock" ] || [ -L "$root_abs/.barrilete/memory.lock" ]; then
  if [ ! -f "$root_abs/scripts/agents/memory-index" ]; then
    echo "install-encargado.sh: $root_abs has .barrilete/memory.lock and no scripts/agents/memory-index: the shared memory cannot be read." >&2; exit 66
  fi
  # A memory-repo/ with local work, or that memory-index did not make, is never replaced.
  if [ -e "$home_abs/memory-repo" ] || [ -L "$home_abs/memory-repo" ]; then
    python3 "$root_abs/scripts/agents/memory-index" --check "$home_abs/memory-repo" || {
      echo "install-encargado.sh: $home_abs/memory-repo is not replaced: move it by hand (keep what you need) and run this again. Nothing was written." >&2; exit 65; }
  fi
  MEMORY_TMP=$(mktemp -d "${TMPDIR:-/tmp}/bot-memory-XXXXXX") || { echo "install-encargado.sh: could not create a temporary folder: nothing was written." >&2; exit 73; }
  # exec (below) drops these traps: from there on the Python step removes the folder.
  trap 'rm -rf "$MEMORY_TMP"' EXIT; trap 'exit 130' INT; trap 'exit 143' TERM
  memory_args=(--root "$root_abs" --dest "$MEMORY_TMP/memory-repo" --shown-path "$home_abs/memory-repo")
  [ -z "$memory_url" ] || memory_args+=(--url "$memory_url")
  MEMORY_BLOCK=$(python3 "$root_abs/scripts/agents/memory-index" "${memory_args[@]}") || {
    rm -rf "$MEMORY_TMP"
    echo "install-encargado.sh: memory-index could not give the index of the shared memory (see above): nothing was written." >&2; exit 67; }
else
  echo "install-encargado.sh: warning: $root_abs has no .barrilete/memory.lock: the section is written with no memory index." >&2
fi

exec python3 - "$home_abs" "$root_abs" "$project" "$dry" "$coord" <<'PY'
import atexit, json, os, shutil, sys, tempfile

home, root, project, dry, coord = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4] == "yes", sys.argv[5]
rules_block = os.environ.get("RULES_BLOCK", "").rstrip("\n")   # the role's rules (kit/ADR-012 D7), or "" with no rules.lock
memory_block = os.environ.get("MEMORY_BLOCK", "").rstrip("\n")   # the index of the shared memory, or "" with no memory.lock
memory_tmp = os.environ.get("MEMORY_TMP", "")   # where memory-index left the copy of the memory
memory_dst = os.path.join(home, "memory-repo")
if memory_tmp:
    atexit.register(shutil.rmtree, memory_tmp, ignore_errors=True)
MARK = "(kit/ADR-009 D9)"
BEGIN, END = "<!-- encargado:begin -->", "<!-- encargado:end -->"
settings = os.path.join(home, ".claude", "settings.json")
skill_src = os.path.join(root, ".claude", "skills", "encargado")
skill_dst = os.path.join(home, "skills", "encargado")
rotate_src = os.path.join(root, ".claude", "skills", "rotate-room-chat")   # to rotate the room chat (#426)
rotate_dst = os.path.join(home, "skills", "rotate-room-chat")
soul = os.path.join(home, "SOUL.md")
coord_file = os.path.join(home, "coordinador.txt")


def fail(code, msg):
    print(f"install-encargado.sh: {msg}", file=sys.stderr)
    sys.exit(code)


def dq(s):
    """s between double quotes for sh: only \\ " $ and ` are special there (an apostrophe or a space stays literal)."""
    for c in '\\"$`':
        s = s.replace(c, "\\" + c)
    return '"' + s + '"'


guard = dq(os.path.join(root, "scripts", "agents", "guardrails.py"))
command = (f"f={guard}; [ -f \"$f\" ] || {{ echo \"encargado: $f is missing, the command is blocked {MARK}\" >&2; exit 2; }}; "
           f"python3 \"$f\"; rc=$?; [ \"$rc\" -eq 0 ] && exit 0; "
           f"[ \"$rc\" -eq 2 ] || echo \"encargado: guardrails.py ended with $rc, the command is blocked {MARK}\" >&2; exit 2")

# settings.json: keep everything, drop a hook this script wrote before, add the current one.
data = {}
if os.path.lexists(settings):
    if os.path.islink(settings) or not os.path.isfile(settings):
        fail(65, f"{settings} is not a regular file; fix it by hand")
    try:
        with open(settings, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        fail(65, f"{settings} is not valid JSON ({e}); fix it by hand, nothing was written")
    if not isinstance(data, dict):
        fail(65, f"{settings} is not a JSON object; fix it by hand, nothing was written")
hooks = data.setdefault("hooks", {})
if not isinstance(hooks, dict) or not isinstance(hooks.setdefault("PreToolUse", []), list):
    fail(65, f"{settings}: hooks.PreToolUse is not a list; fix it by hand, nothing was written")
groups = []
for g in hooks["PreToolUse"]:
    if isinstance(g, dict) and isinstance(g.get("hooks"), list):
        kept = [h for h in g["hooks"] if not (isinstance(h, dict) and MARK in str(h.get("command", "")))]
        if not kept and g["hooks"]:
            continue
        g = dict(g, hooks=kept)
    groups.append(g)
groups.append({"matcher": "Bash", "hooks": [{"type": "command", "command": command}]})
hooks["PreToolUse"] = groups
settings_text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"

# SOUL.md: keep what was there, replace the section if it exists.
section = "\n".join([
    BEGIN,
    "## Encargado",
    "",
    f"I am the encargado of the project **{project}** (kit/ADR-009). Its main checkout is `{root}`: I work from there",
    "with `cd <root> && …` and follow the `encargado` skill on every wake. I never merge, approve or publish on a PR",
    "without the person's \"yes\" in this chat. This section is written by `scripts/agents/install-encargado.sh`:",
    "run it again instead of editing it.",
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

if coord and os.path.lexists(coord_file) and (os.path.islink(coord_file) or not os.path.isfile(coord_file)):
    fail(65, f"{coord_file} is not a regular file; fix it by hand, nothing was written")

if dry:
    print(f"Would write {settings}: the guardrails hook -> {os.path.join(root, 'scripts', 'agents', 'guardrails.py')}")
    print(f"Would copy {skill_src} to {skill_dst}")
    print(f"Would copy {rotate_src} to {rotate_dst}")
    print(f"Would {'update' if update else 'add'} the encargado section of {soul}" + (", with the rules block" if rules_block else ""))
    if rules_block:
        print(f"Would write the rules block ({rules_block.splitlines()[0].split()[2]}) inside it")
    if coord:
        print(f"Would write {coord_file}: {coord}")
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
    fd, p = tempfile.mkstemp(prefix=".encargado-", dir=d)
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
            print(f"install-encargado.sh: could not undo a step ({e}); check {home} by hand", file=sys.stderr)


try:
    # Everything is prepared first, settings.json first: if it cannot be written, nothing else is.
    if os.path.exists(settings) and not os.access(settings, os.W_OK):
        raise PermissionError(f"{settings} is not writable")
    settings_tmp = temp_file(settings, settings_text)
    settings_old = temp_file(settings, open(settings, encoding="utf-8").read()) if os.path.exists(settings) else None
    os.makedirs(os.path.dirname(skill_dst), exist_ok=True)
    skill_tmp = tempfile.mkdtemp(prefix=".encargado-", dir=os.path.dirname(skill_dst))
    made.append(skill_tmp)
    shutil.copytree(skill_src, os.path.join(skill_tmp, "encargado"), symlinks=True)
    rotate_tmp = tempfile.mkdtemp(prefix=".encargado-", dir=os.path.dirname(rotate_dst))
    made.append(rotate_tmp)
    shutil.copytree(rotate_src, os.path.join(rotate_tmp, "rotate-room-chat"), symlinks=True)
    if memory_block:
        memory_new = tempfile.mkdtemp(prefix=".encargado-", dir=home)
        made.append(memory_new)
        shutil.copytree(os.path.join(memory_tmp, "memory-repo"), os.path.join(memory_new, "memory-repo"), symlinks=True)
    soul_tmp = temp_file(soul, soul_text)
    coord_tmp = temp_file(coord_file, coord + "\n") if coord else None
    coord_old = temp_file(coord_file, open(coord_file, encoding="utf-8").read()) if coord and os.path.exists(coord_file) else None
    # Then put in place, in that order; each step leaves how to undo it.
    os.replace(settings_tmp, settings)
    made.remove(settings_tmp)
    undo.append((lambda: os.replace(settings_old, settings)) if settings_old else (lambda: os.unlink(settings)))
    if os.path.lexists(skill_dst):
        old_skill = os.path.join(skill_tmp, "old")
        os.rename(skill_dst, old_skill)
        undo.append(lambda: os.rename(old_skill, skill_dst))
    os.rename(os.path.join(skill_tmp, "encargado"), skill_dst)
    undo.append(lambda: shutil.rmtree(skill_dst))
    if os.path.lexists(rotate_dst):
        old_rotate = os.path.join(rotate_tmp, "old")
        os.rename(rotate_dst, old_rotate)
        undo.append(lambda: os.rename(old_rotate, rotate_dst))
    os.rename(os.path.join(rotate_tmp, "rotate-room-chat"), rotate_dst)
    undo.append(lambda: shutil.rmtree(rotate_dst))
    if coord_tmp:
        os.replace(coord_tmp, coord_file)
        made.remove(coord_tmp)
        undo.append((lambda: os.replace(coord_old, coord_file)) if coord_old else (lambda: os.unlink(coord_file)))
    if memory_block:
        if os.path.lexists(memory_dst):
            old_memory = os.path.join(memory_new, "old")
            os.rename(memory_dst, old_memory)
            undo.append(lambda: os.rename(old_memory, memory_dst))
        os.rename(os.path.join(memory_new, "memory-repo"), memory_dst)
        undo.append(lambda: shutil.rmtree(memory_dst))
    os.replace(soul_tmp, soul)
    made.remove(soul_tmp)
except OSError as e:
    rollback()
    cleanup()
    fail(73, f"could not write in {home} ({e}); what was there before was put back")
cleanup()

print(f"Installed the encargado of {project} in {home}:")
print(f"  {settings}: guardrails hook -> {os.path.join(root, 'scripts', 'agents', 'guardrails.py')}")
print(f"  {skill_dst}")
print(f"  {rotate_dst}")
print(f"  {soul}: encargado section" + (", with the rules block" if rules_block else ""))
if coord:
    print(f"  {coord_file}: {coord}")
if memory_block:
    print(f"  {memory_dst}: the shared memory, at the SHA of memory.lock")
PY
