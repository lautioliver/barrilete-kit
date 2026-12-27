#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2319,SC2016  # out lo asigna tap_run; el $? de una aserción es el de la aserción; los backticks de las reglas son texto
# Tests de scripts/agents/install-coordinador.sh y de la skill coordinador (ADR-010, #417).
# El coordinador es el bot que está por encima de los encargados de varios repos de un mismo proyecto: el instalador
# deja en su casa la skill, el hook de guardrails, una sección de SOUL.md y encargados.json (qué bot es el
# encargado de cada repo y dónde está su checkout principal).
# Todo pasa en carpetas temporales: una casa de bot falsa y un checkout falso con la skill y guardrails.py del kit.
# La ruta del checkout lleva un espacio y un apóstrofo, para probar las comillas del hook.
# Uso: bash scripts/agents/test-install-coordinador.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-install-coordinador-XXXXXX")
TMP=$(cd "$TMP" && pwd -P)
# shellcheck disable=SC2016  # se expande al salir, no ahora
tap_at_exit 'chmod -R u+w "$TMP"; rm -rf "$TMP"'

# El checkout del kit desde el que se corre el instalador: un repo git con el script, la skill y guardrails.py.
KIT="$TMP/kit o'neil"
mkdir -p "$KIT/.claude/skills" "$KIT/scripts/agents"
cp -R "$RAIZ/.claude/skills/coordinador" "$KIT/.claude/skills/coordinador"
cp -R "$RAIZ/.claude/skills/rotate-room-chat" "$KIT/.claude/skills/rotate-room-chat"
cp "$RAIZ/scripts/agents/guardrails.py" "$KIT/scripts/agents/guardrails.py"
cp "$RAIZ/scripts/agents/install-coordinador.sh" "$KIT/scripts/agents/install-coordinador.sh"
git -C "$KIT" init -q
INST="$KIT/scripts/agents/install-coordinador.sh"
GUARD="$KIT/scripts/agents/guardrails.py"

# nuevo_repo <dir>: el checkout principal de un repo del proyecto.
nuevo_repo() { mkdir -p "$1" && git -C "$1" init -q; }
nuevo_repo "$TMP/web"
nuevo_repo "$TMP/api con espacio"

# nueva_casa <dir>: una casa de bot como la que crea Orca (bot.json, SOUL.md, AGENTS.md, CLAUDE.md y los symlinks de skills).
nueva_casa() {
  mkdir -p "$1/skills" "$1/memory" "$1/.claude" "$1/.agents"
  ln -s "$1/skills" "$1/.claude/skills"
  ln -s "$1/skills" "$1/.agents/skills"
  printf '{"id":"x","name":"Encargado Poncho","agent":"claude"}\n' >"$1/bot.json"
  printf '# Encargado Poncho\n\nLo que escribió la persona.\n' >"$1/SOUL.md"
  printf 'agents de orca\n' >"$1/AGENTS.md"
  printf 'claude de orca\n' >"$1/CLAUDE.md"
}

# repos <encargados.json>: una línea "repo|checkout|encargado" por repo de la lista (vacío si el JSON no se lee).
cat >"$TMP/repos.py" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    sys.exit(0)
for r in data.get("repos") or []:
    print("|".join([r.get("repo", ""), r.get("checkout", ""), r.get("encargado", "")]))
PY
# proyecto <encargados.json>: el campo project.
cat >"$TMP/proyecto.py" <<'PY'
import json, sys
try:
    print(json.load(open(sys.argv[1], encoding="utf-8")).get("project", ""))
except Exception:
    sys.exit(0)
PY
# hooks <settings.json>: una línea por comando de hook de PreToolUse con matcher Bash (vacío si el JSON no se lee).
cat >"$TMP/hooks.py" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
for entry in (data.get("hooks") or {}).get("PreToolUse") or []:
    if entry.get("matcher") == "Bash":
        for h in entry.get("hooks") or []:
            print(h.get("command", "").replace("\n", " "))
PY
# cuenta <texto> <archivo>: cuántas líneas del archivo contienen el texto.
cat >"$TMP/cuenta.py" <<'PY'
import sys
print(sum(sys.argv[1] in l for l in open(sys.argv[2], encoding="utf-8")))
PY

# --- Instala en una casa nueva: la skill, la sección de SOUL.md, el hook de guardrails y la lista de encargados.
CASA="$TMP/casa"
nueva_casa "$CASA"
printf '{"_mio": 1, "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "echo otro"}]}]}}\n' >"$CASA/.claude/settings.json"
tap_run out 0 "$INST" --home "$CASA" --project poncho --repo acme/web --checkout "$TMP/web" --encargado "Encargado web"
[ "$TAP_RC" = 0 ]; tap_check $? "instala: termina con 0" "status $TAP_RC: $out"
tap_run out 0 python3 -c 'import os,sys; a,b=sys.argv[1:]; print(os.path.isfile(b) and open(a,"rb").read()==open(b,"rb").read())' "$KIT/.claude/skills/coordinador/SKILL.md" "$CASA/skills/coordinador/SKILL.md"
[ "$out" = True ]; tap_check $? "instala: copia la skill a skills/coordinador"
[ -f "$CASA/.claude/skills/coordinador/SKILL.md" ]; tap_check $? "instala: la skill se ve por .claude/skills"
# La skill para rotar el chat de sala (#426) va con la del rol, con su pending.py y su context.py.
tap_run out 0 python3 -c 'import os,sys; a,b=sys.argv[1:]; print(os.path.isfile(b) and open(a,"rb").read()==open(b,"rb").read())' "$KIT/.claude/skills/rotate-room-chat/SKILL.md" "$CASA/skills/rotate-room-chat/SKILL.md"
[ "$out" = True ]; tap_check $? "instala: copia la skill rotate-room-chat"
[ -f "$CASA/.claude/skills/rotate-room-chat/pending.py" ]; tap_check $? "instala: rotate-room-chat lleva pending.py y se ve por .claude/skills"
[ -f "$CASA/skills/rotate-room-chat/context.py" ]; tap_check $? "instala: rotate-room-chat lleva context.py"
grep -qF "Lo que escribió la persona." "$CASA/SOUL.md"; tap_check $? "instala: SOUL.md conserva lo que había"
grep -qF "poncho" "$CASA/SOUL.md"; tap_check $? "instala: SOUL.md nombra el proyecto"
grep -qF "coordinador" "$CASA/SOUL.md"; tap_check $? "instala: SOUL.md nombra la skill coordinador"
grep -qF "encargados.json" "$CASA/SOUL.md"; tap_check $? "instala: SOUL.md dice dónde está la lista de encargados"
tap_run out 0 python3 "$TMP/repos.py" "$CASA/encargados.json"
[ "$out" = "acme/web|$TMP/web|Encargado web" ]; tap_check $? "instala: encargados.json lista el repo con su checkout y su encargado" "$out"
tap_run out 0 python3 "$TMP/proyecto.py" "$CASA/encargados.json"
[ "$out" = poncho ]; tap_check $? "instala: encargados.json lleva el proyecto" "$out"
tap_run out 0 python3 "$TMP/hooks.py" "$CASA/.claude/settings.json"
grep -qF "$GUARD" <<<"$out"; tap_check $? "instala: el hook de guardrails apunta a la ruta absoluta del checkout del kit" "$out"
grep -qF "echo otro" <<<"$out"; tap_check $? "instala: conserva los otros hooks del settings.json"
tap_run out 0 python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("_mio"))' "$CASA/.claude/settings.json"
[ "$out" = 1 ]; tap_check $? "instala: conserva las otras claves del settings.json"
grep -qF '"Encargado Poncho"' "$CASA/bot.json"; tap_check $? "instala: no toca AGENTS.md, CLAUDE.md ni bot.json" bot.json
grep -qx 'agents de orca' "$CASA/AGENTS.md"; tap_check $? "instala: no toca AGENTS.md, CLAUDE.md ni bot.json" AGENTS.md
grep -qx 'claude de orca' "$CASA/CLAUDE.md"; tap_check $? "instala: no toca AGENTS.md, CLAUDE.md ni bot.json" CLAUDE.md

# --- Agregar un repo es una corrida más: suma una entrada y no duplica nada.
tap_run out 0 "$INST" --home "$CASA" --repo acme/api --checkout "$TMP/api con espacio" --encargado "Encargado api"
[ "$TAP_RC" = 0 ]; tap_check $? "segundo repo: termina con 0 (el proyecto sale de encargados.json)" "status $TAP_RC: $out"
tap_run out 0 python3 "$TMP/repos.py" "$CASA/encargados.json"
printf '%s\n' "$out" >"$TMP/repos-2.txt"
grep -qxF "acme/web|$TMP/web|Encargado web" "$TMP/repos-2.txt"; tap_check $? "segundo repo: conserva el primero" "$out"
grep -qxF "acme/api|$TMP/api con espacio|Encargado api" "$TMP/repos-2.txt"; tap_check $? "segundo repo: suma el segundo" "$out"
tap_run out 0 python3 "$TMP/proyecto.py" "$CASA/encargados.json"
[ "$out" = poncho ]; tap_check $? "segundo repo: conserva el proyecto" "$out"
tap_run out 0 "$INST" --home "$CASA" --repo acme/web --checkout "$TMP/web" --encargado "Encargado web 2"
tap_run out 0 python3 "$TMP/repos.py" "$CASA/encargados.json"
printf '%s\n' "$out" >"$TMP/repos-3.txt"
tap_run n 0 python3 "$TMP/cuenta.py" "acme/web|" "$TMP/repos-3.txt"
[ "$n" = 1 ]; tap_check $? "mismo repo otra vez: reemplaza la entrada, no la repite" "veces: $n"
grep -qxF "acme/web|$TMP/web|Encargado web 2" "$TMP/repos-3.txt"; tap_check $? "mismo repo otra vez: queda el encargado nuevo" "$out"
tap_run out 0 "$INST" --home "$CASA"
[ "$TAP_RC" = 0 ]; tap_check $? "sin --repo: reinstala y termina con 0" "status $TAP_RC: $out"
tap_run out 0 python3 "$TMP/repos.py" "$CASA/encargados.json"
tap_run n 0 python3 "$TMP/cuenta.py" "acme/" "$TMP/repos-3.txt"
[ "$n" = 2 ]; tap_check $? "sin --repo: la lista de repos queda como estaba" "veces: $n"
tap_run out 0 python3 "$TMP/hooks.py" "$CASA/.claude/settings.json"
printf '%s\n' "$out" >"$TMP/hooks-2.txt"
tap_run n 0 python3 "$TMP/cuenta.py" "$GUARD" "$TMP/hooks-2.txt"
[ "$n" = 1 ]; tap_check $? "varias corridas: un solo hook de guardrails" "hooks: $n"
tap_run n 0 python3 "$TMP/cuenta.py" "coordinador:begin" "$CASA/SOUL.md"
[ "$n" = 1 ]; tap_check $? "varias corridas: una sola sección en SOUL.md" "veces: $n"
tap_run n 0 python3 "$TMP/cuenta.py" "Lo que escribió la persona." "$CASA/SOUL.md"
[ "$n" = 1 ]; tap_check $? "varias corridas: SOUL.md conserva lo que había una vez" "veces: $n"
[ ! -e "$CASA/skills/coordinador/coordinador" ]; tap_check $? "varias corridas: no anida la skill dentro de sí misma"
[ ! -e "$CASA/skills/rotate-room-chat/rotate-room-chat" ]; tap_check $? "varias corridas: no anida rotate-room-chat dentro de sí misma"
[ -f "$CASA/skills/rotate-room-chat/SKILL.md" ]; tap_check $? "varias corridas: rotate-room-chat sigue instalada"

# --- Lo que no es válido se rechaza con 64 y no escribe nada.
sin_nada() { # sin_nada <casa>: 0 si la casa no tiene nada instalado
  [ ! -e "$1/encargados.json" ] && [ ! -e "$1/skills/coordinador" ] && [ ! -e "$1/.claude/settings.json" ]
}
mkdir "$TMP/no-casa"
tap_run out 64 "$INST" --home "$TMP/no-casa" --project poncho
[ "$TAP_RC" = 64 ]; tap_check $? "sin bot.json: no es una casa de bot, termina con 64" "status $TAP_RC: $out"
[ ! -e "$TMP/no-casa/skills" ]; tap_check $? "sin bot.json: no escribe nada"
C1="$TMP/casa-sin-proyecto"
nueva_casa "$C1"
tap_run out 64 "$INST" --home "$C1"
[ "$TAP_RC" = 64 ]; tap_check $? "primera vez sin --project: termina con 64" "status $TAP_RC: $out"
sin_nada "$C1"; tap_check $? "primera vez sin --project: no escribe nada"
C2="$TMP/casa-repo-malo"
nueva_casa "$C2"
tap_run out 64 "$INST" --home "$C2" --project poncho --repo "no es un repo" --checkout "$TMP/web" --encargado "E"
[ "$TAP_RC" = 64 ]; tap_check $? "--repo sin la forma dueño/nombre: termina con 64" "status $TAP_RC: $out"
sin_nada "$C2"; tap_check $? "--repo sin la forma dueño/nombre: no escribe nada"
tap_run out 64 "$INST" --home "$C2" --project poncho --repo acme/web --encargado "E"
[ "$TAP_RC" = 64 ]; tap_check $? "--repo sin --checkout: termina con 64" "status $TAP_RC: $out"
tap_run out 64 "$INST" --home "$C2" --project poncho --repo acme/web --checkout "$TMP/web"
[ "$TAP_RC" = 64 ]; tap_check $? "--repo sin --encargado: termina con 64" "status $TAP_RC: $out"
tap_run out 64 "$INST" --home "$C2" --project poncho --checkout "$TMP/web"
[ "$TAP_RC" = 64 ]; tap_check $? "--checkout sin --repo: termina con 64" "status $TAP_RC: $out"
sin_nada "$C2"; tap_check $? "repo incompleto: no escribe nada"
mkdir "$TMP/no-git"
tap_run out 64 "$INST" --home "$C2" --project poncho --repo acme/web --checkout "$TMP/no-git" --encargado "E"
[ "$TAP_RC" = 64 ]; tap_check $? "--checkout que no es un checkout de git: termina con 64" "status $TAP_RC: $out"
git -C "$TMP/web" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$TMP/web" worktree add -q --detach "$TMP/un-worktree"
tap_run out 64 "$INST" --home "$C2" --project poncho --repo acme/web --checkout "$TMP/un-worktree" --encargado "E"
[ "$TAP_RC" = 64 ]; tap_check $? "--checkout que es un worktree: termina con 64" "status $TAP_RC: $out"
sin_nada "$C2"; tap_check $? "checkout inválido: no escribe nada"
tap_run out 64 "$INST" --home "$C2" --project poncho --repo acme/web --checkout "$TMP/web" --encargado $'dos\nlíneas'
[ "$TAP_RC" = 64 ]; tap_check $? "encargado con salto de línea: termina con 64" "status $TAP_RC: $out"
tap_run out 64 "$INST" --home "$C2" --project $'dos\nlíneas'
[ "$TAP_RC" = 64 ]; tap_check $? "proyecto con salto de línea: termina con 64" "status $TAP_RC: $out"
tap_run out 64 "$INST" --home "$C2" --project "x <!-- coordinador:end --> y"
[ "$TAP_RC" = 64 ]; tap_check $? "proyecto con una marca de la sección: termina con 64" "status $TAP_RC: $out"
sin_nada "$C2"; tap_check $? "nombres inválidos: no escribe nada"
# Un repo bueno seguido de uno malo: no queda a medias.
tap_run out 64 "$INST" --home "$C2" --project poncho --repo acme/web --checkout "$TMP/web" --encargado "E" --repo acme/api --checkout "$TMP/no-git" --encargado "F"
[ "$TAP_RC" = 64 ]; tap_check $? "un repo bueno y uno malo: termina con 64" "status $TAP_RC: $out"
sin_nada "$C2"; tap_check $? "un repo bueno y uno malo: no escribe nada"
# Dos repos con el mismo encargado: es un error de tipeo, se rechaza sin escribir.
tap_run out 64 "$INST" --home "$C2" --project poncho --repo acme/web --checkout "$TMP/web" --encargado "Mismo" --repo acme/api --checkout "$TMP/api con espacio" --encargado "Mismo"
[ "$TAP_RC" = 64 ]; tap_check $? "dos repos con el mismo encargado: termina con 64" "status $TAP_RC: $out"
sin_nada "$C2"; tap_check $? "dos repos con el mismo encargado: no escribe nada"
# Dos repos en la misma corrida: ambos entran.
C3="$TMP/casa-dos-repos"
nueva_casa "$C3"
tap_run out 0 "$INST" --home "$C3" --project poncho --repo acme/web --checkout "$TMP/web" --encargado "E1" --repo acme/api --checkout "$TMP/api con espacio" --encargado "E2"
tap_run out 0 python3 "$TMP/repos.py" "$C3/encargados.json"
[ "$out" = "$(printf 'acme/web|%s|E1\nacme/api|%s|E2' "$TMP/web" "$TMP/api con espacio")" ]; tap_check $? "dos repos en una corrida: entran los dos en orden" "$out"

# --- Un encargados.json roto, o un settings.json roto: 65 sin pisar nada.
C4="$TMP/casa-json-roto"
nueva_casa "$C4"
printf '{ esto no es json\n' >"$C4/encargados.json"
tap_run out 65 "$INST" --home "$C4" --project poncho --repo acme/web --checkout "$TMP/web" --encargado "E"
[ "$TAP_RC" = 65 ]; tap_check $? "encargados.json roto: termina con 65" "status $TAP_RC: $out"
grep -qxF '{ esto no es json' "$C4/encargados.json"; tap_check $? "encargados.json roto: no lo pisa"
[ ! -e "$C4/skills/coordinador" ]; tap_check $? "encargados.json roto: no instala la skill"
C5="$TMP/casa-settings-roto"
nueva_casa "$C5"
printf '{ esto no es json\n' >"$C5/.claude/settings.json"
tap_run out 65 "$INST" --home "$C5" --project poncho
[ "$TAP_RC" = 65 ]; tap_check $? "settings.json roto: termina con 65" "status $TAP_RC: $out"
grep -qxF '{ esto no es json' "$C5/.claude/settings.json"; tap_check $? "settings.json roto: no lo pisa"
[ ! -e "$C5/encargados.json" ] && [ ! -e "$C5/skills/coordinador" ]; tap_check $? "settings.json roto: no escribe nada más"
C6="$TMP/casa-lista"
nueva_casa "$C6"
printf '[]\n' >"$C6/encargados.json"
tap_run out 65 "$INST" --home "$C6" --project poncho
[ "$TAP_RC" = 65 ]; tap_check $? "encargados.json que no es un objeto: termina con 65" "status $TAP_RC: $out"
# SOUL.md con la marca de inicio y sin la de fin: 65 sin escribir.
C7="$TMP/casa-inicio-suelto"
nueva_casa "$C7"
printf '# Encargado\n\nLa marca es <!-- coordinador:begin -->.\n' >"$C7/SOUL.md"
cp "$C7/SOUL.md" "$TMP/soul-inicio-antes"
tap_run out 65 "$INST" --home "$C7" --project poncho
[ "$TAP_RC" = 65 ]; tap_check $? "SOUL.md con inicio sin fin: termina con 65" "status $TAP_RC: $out"
cmp -s "$TMP/soul-inicio-antes" "$C7/SOUL.md"; tap_check $? "SOUL.md con inicio sin fin: no lo toca"
sin_nada "$C7"; tap_check $? "SOUL.md con inicio sin fin: no escribe nada más"

# --- Un kit sin la skill (modo --small) o sin guardrails.py: 66.
KIT2="$TMP/kit-sin-skill"
mkdir -p "$KIT2/scripts/agents"
cp "$RAIZ/scripts/agents/guardrails.py" "$KIT2/scripts/agents/guardrails.py"
cp "$RAIZ/scripts/agents/install-coordinador.sh" "$KIT2/scripts/agents/install-coordinador.sh"
git -C "$KIT2" init -q
C8="$TMP/casa-kit-sin-skill"
nueva_casa "$C8"
tap_run out 66 "$KIT2/scripts/agents/install-coordinador.sh" --home "$C8" --project poncho
[ "$TAP_RC" = 66 ]; tap_check $? "kit sin la skill: termina con 66" "status $TAP_RC: $out"
sin_nada "$C8"; tap_check $? "kit sin la skill: no escribe nada"
# Un kit con la skill del rol pero sin rotate-room-chat: 66, sin escribir nada (la skill de rotar no es opcional).
KIT4="$TMP/kit-sin-rotar"
mkdir -p "$KIT4/.claude/skills" "$KIT4/scripts/agents"
cp -R "$RAIZ/.claude/skills/coordinador" "$KIT4/.claude/skills/coordinador"
cp "$RAIZ/scripts/agents/guardrails.py" "$KIT4/scripts/agents/guardrails.py"
cp "$RAIZ/scripts/agents/install-coordinador.sh" "$KIT4/scripts/agents/install-coordinador.sh"
git -C "$KIT4" init -q
C8R="$TMP/casa-kit-sin-rotar"
nueva_casa "$C8R"
tap_run out 66 "$KIT4/scripts/agents/install-coordinador.sh" --home "$C8R" --project poncho
[ "$TAP_RC" = 66 ]; tap_check $? "kit sin rotate-room-chat: termina con 66" "status $TAP_RC: $out"
[ ! -e "$C8R/.claude/settings.json" ]; tap_check $? "kit sin rotate-room-chat: no escribe settings.json"

# Un paso posterior que falla (#426): con una rotate-room-chat ya instalada, si no se puede poner SOUL.md en su lugar,
# vuelve la versión anterior y no queda la nueva. El falso es un sitecustomize en PYTHONPATH que hace fallar el
# os.replace sobre SOUL.md; el instalador no toca nada fuera de $TMP (git solo corre sobre los checkouts falsos).
mkdir -p "$TMP/falla-soul"
cat >"$TMP/falla-soul/sitecustomize.py" <<'PY'
import os
_replace = os.replace
def replace(src, dst, *a, **k):
    if os.path.basename(str(dst)) == "SOUL.md":
        raise PermissionError(1, "falso: SOUL.md no se puede reemplazar", str(dst))
    return _replace(src, dst, *a, **k)
os.replace = replace
PY
C_FS="$TMP/casa-falla-soul"
nueva_casa "$C_FS"
mkdir -p "$C_FS/skills/rotate-room-chat"
printf 'vieja\n' >"$C_FS/skills/rotate-room-chat/SKILL.md"
cp "$C_FS/SOUL.md" "$TMP/soul-falla-antes"
tap_run out 73 env PYTHONPATH="$TMP/falla-soul" "$INST" --home "$C_FS" --project poncho --repo acme/web --checkout "$TMP/web" --encargado "Encargado web"
[ "$TAP_RC" = 73 ]; tap_check $? "falla un paso posterior: termina con 73" "status $TAP_RC: $out"
[ -f "$C_FS/skills/rotate-room-chat/SKILL.md" ] && grep -qx vieja "$C_FS/skills/rotate-room-chat/SKILL.md"; tap_check $? "falla un paso posterior: vuelve la rotate-room-chat anterior"
[ ! -e "$C_FS/skills/rotate-room-chat/pending.py" ]; tap_check $? "falla un paso posterior: no queda la rotate-room-chat nueva"
[ -z "$(find "$C_FS/skills" -maxdepth 1 -name '.coordinador-*')" ]; tap_check $? "falla un paso posterior: no deja carpetas temporales"
[ ! -e "$C_FS/.claude/settings.json" ]; tap_check $? "falla un paso posterior: saca el settings.json que escribió"
cmp -s "$TMP/soul-falla-antes" "$C_FS/SOUL.md"; tap_check $? "falla un paso posterior: no toca SOUL.md"

# --- --dry-run muestra qué haría y no escribe nada.
C9="$TMP/casa-dry"
nueva_casa "$C9"
cp "$C9/SOUL.md" "$TMP/soul-dry-antes"
tap_run antes 0 find "$C9" -print
tap_run out 0 "$INST" --home "$C9" --project poncho --repo acme/web --checkout "$TMP/web" --encargado "E" --dry-run
[ "$TAP_RC" = 0 ]; tap_check $? "dry-run: termina con 0" "status $TAP_RC: $out"
grep -qF "$C9/encargados.json" <<<"$out"; tap_check $? "dry-run: dice qué encargados.json escribiría" "$out"
grep -qF "$C9/skills/coordinador" <<<"$out"; tap_check $? "dry-run: dice dónde copiaría la skill" "$out"
grep -qF "$C9/skills/rotate-room-chat" <<<"$out"; tap_check $? "dry-run: dice dónde copiaría rotate-room-chat" "$out"
tap_run despues 0 find "$C9" -print
[ "$antes" = "$despues" ]; tap_check $? "dry-run: no crea ni borra archivos"
cmp -s "$TMP/soul-dry-antes" "$C9/SOUL.md"; tap_check $? "dry-run: no toca SOUL.md"

# --- Si no puede escribir el settings.json: 73 y no deja nada a medias.
C10="$TMP/casa-ro"
nueva_casa "$C10"
cp "$C10/SOUL.md" "$TMP/soul-ro-antes"
if [ "$(id -u)" = 0 ]; then
  for c in "sin settings.json: termina con 73" "sin settings.json: no instala la skill" "sin settings.json: no instala rotate-room-chat" "sin settings.json: no toca SOUL.md" "sin settings.json: no deja encargados.json"; do
    tap_skip "$c" "corre como root: chmod no impide escribir"
  done
else
  chmod a-w "$C10/.claude"
  tap_run out 73 "$INST" --home "$C10" --project poncho --repo acme/web --checkout "$TMP/web" --encargado "E"
  chmod u+w "$C10/.claude"
  [ "$TAP_RC" = 73 ]; tap_check $? "sin settings.json: termina con 73" "status $TAP_RC: $out"
  [ ! -e "$C10/skills/coordinador" ]; tap_check $? "sin settings.json: no instala la skill"
  [ ! -e "$C10/skills/rotate-room-chat" ]; tap_check $? "sin settings.json: no instala rotate-room-chat"
  cmp -s "$TMP/soul-ro-antes" "$C10/SOUL.md"; tap_check $? "sin settings.json: no toca SOUL.md"
  [ ! -e "$C10/encargados.json" ]; tap_check $? "sin settings.json: no deja encargados.json"
fi

# --- El hook que quedó en la casa, corrido como lo corre Claude Code (con el JSON del comando por stdin), desde la casa.
# guardrails.py del checkout falso no tiene learning.py al lado: no deja eventos fuera del tmp.
tap_run out 0 python3 "$TMP/hooks.py" "$CASA/.claude/settings.json"
printf '%s\n' "$out" | grep -F "kit/ADR-010" >"$TMP/hook.sh"
entrada() { printf '{"tool_name": "Bash", "tool_input": {"command": "%s"}, "cwd": "%s"}\n' "$1" "$CASA" >"$TMP/in.json"; }
entrada "gh pr merge 12"
tap_run out 2 bash "$TMP/hook.sh" <"$TMP/in.json"
[ "$TAP_RC" = 2 ]; tap_check $? "hook: bloquea gh pr merge" "status $TAP_RC: $out"
entrada "ls -la"
tap_run out 0 bash "$TMP/hook.sh" <"$TMP/in.json"
[ "$TAP_RC" = 0 ]; tap_check $? "hook: deja pasar un comando común" "status $TAP_RC: $out"
mv "$GUARD" "$GUARD.lejos"
tap_run out 2 bash "$TMP/hook.sh" <"$TMP/in.json"
mv "$GUARD.lejos" "$GUARD"
[ "$TAP_RC" = 2 ]; tap_check $? "hook: sin guardrails.py bloquea (falla cerrado)" "status $TAP_RC: $out"

# --- Una ruta hostil: el nombre del checkout del kit no se ejecuta nunca, ni al instalar ni en el hook.
KIT3="$TMP/raro \$(touch $TMP/pwned) \`touch $TMP/pwned2\` \"x\""
mkdir -p "$KIT3/.claude/skills" "$KIT3/scripts/agents"
cp -R "$RAIZ/.claude/skills/coordinador" "$KIT3/.claude/skills/coordinador"
cp -R "$RAIZ/.claude/skills/rotate-room-chat" "$KIT3/.claude/skills/rotate-room-chat"
cp "$RAIZ/scripts/agents/guardrails.py" "$KIT3/scripts/agents/guardrails.py"
cp "$RAIZ/scripts/agents/install-coordinador.sh" "$KIT3/scripts/agents/install-coordinador.sh"
git -C "$KIT3" init -q
C11="$TMP/casa-rara"
nueva_casa "$C11"
tap_run out 0 "$KIT3/scripts/agents/install-coordinador.sh" --home "$C11" --project poncho
[ "$TAP_RC" = 0 ]; tap_check $? "ruta hostil: instala" "status $TAP_RC: $out"
tap_run out 0 python3 "$TMP/hooks.py" "$C11/.claude/settings.json"
printf '%s\n' "$out" | grep -F "kit/ADR-010" >"$TMP/hook11.sh"
entrada "gh pr merge 12"
tap_run out 2 bash "$TMP/hook11.sh" <"$TMP/in.json"
[ "$TAP_RC" = 2 ]; tap_check $? "ruta hostil: el hook encuentra guardrails.py y bloquea" "status $TAP_RC: $out"
[ ! -e "$TMP/pwned" ] && [ ! -e "$TMP/pwned2" ]; tap_check $? "ruta hostil: no ejecuta nada del nombre"

# --- -h muestra la ayuda entera, hasta la última línea de los códigos de salida.
tap_run out 0 "$INST" -h
grep -qF "could not be written (what was there is put back)." <<<"$out"; tap_check $? "ayuda: muestra todos los códigos de salida" "$out"
! grep -qF "set -uo pipefail" <<<"$out"; tap_check $? "ayuda: no imprime el código del script" "$out"

# alcance.py <en|es> <archivo>: imprime la línea (y sale con 0) si una línea habilita publicar una revisión con el «sí» reenviado por el coordinador.
# Una línea que junta el coordinador, publicar una revisión y una cita (quoted / citado) tiene que decir "never" / "nunca": la que
# dice que la cita habilita publicar, aunque agregue que el «sí» a una tanda no alcanza, no pasa.
cat >"$TMP/alcance.py" <<'PY'
import re, sys
lang, path = sys.argv[1], sys.argv[2]
words = {"en": (r"coordinador", r"publish\w*[^.\n]*review|review[^.\n]*publish", r"quot", r"never"),
         "es": (r"coordinador", r"publicar[^.\n]*revisi|revisi[^.\n]*publicar", r"cita", r"nunca")}[lang]
for n, line in enumerate(open(path, encoding="utf-8"), 1):
    low = line.lower()
    if all(re.search(w, low) for w in words[:3]) and not re.search(words[3], low):
        print(f"{path}:{n}: junta coordinador, publicar una revisión y una cita sin decir que nunca")
PY

# --- La skill: lo que decide el ADR-010 está escrito.
# Solo en la plantilla: el README de un proyecto es suyo y no explica el bot.
SK="$RAIZ/.claude/skills/coordinador"
if [ -f "$RAIZ/scripts/init-template.sh" ]; then
  f=SKILL.md
  grep -qF -- "--type handoff" "$SK/$f"; tap_check $? "skill: pasa el trabajo con un handoff al encargado" "$f"
  grep -qF "encargados.json" "$SK/$f"; tap_check $? "skill: lee qué encargado es de cada repo en encargados.json" "$f"
  grep -qF "orca bot list" "$SK/$f"; tap_check $? "skill: dice que no deduce el encargado de orca bot list" "$f"
  grep -qF "worker-start" "$SK/$f"; tap_check $? "skill: nombra worker-start para prohibirlo" "$f"
  grep -qF "worktree" "$SK/$f"; tap_check $? "skill: nombra los worktrees para prohibir tocarlos" "$f"
  grep -qF "ADR-010" "$SK/$f"; tap_check $? "skill: cita el ADR-010" "$f"
  grep -qF "install-coordinador.sh" "$SK/$f"; tap_check $? "skill: dice cómo se instala" "$f"
  grep -qF "MEMORY.md" "$SK/$f"; tap_check $? "skill: guarda lo que espera en MEMORY.md" "$f"
  grep -qF "3 implementing per encargado" "$SK/SKILL.md"; tap_check $? "skill: el límite de 3 se cuenta por encargado"

  # La enmienda de ADR-009 D3 (decidida por la persona): el «sí» pasa por el coordinador citado, nunca uno propio.
  grep -qF "word for word" "$SK/SKILL.md"; tap_check $? "skill coordinador: pasa el «sí» de la persona palabra por palabra"
  grep -qF "Never write a «yes» of your own" "$SK/SKILL.md"; tap_check $? "skill coordinador: nunca escribe un «sí» propio"
  grep -qF "## 5. A handoff from the coordinador" "$RAIZ/.claude/skills/encargado/SKILL.md"; tap_check $? "skill encargado: tiene la sección de handoffs del coordinador"
  grep -qF "quotes the person's own words" "$RAIZ/.claude/skills/encargado/SKILL.md"; tap_check $? "skill encargado: solo acepta un «sí» que cita a la persona"
  # El «sí» reenviado vale solo para lanzar una tanda (ADR-010 D5, enmienda de ADR-009 D3 y D4): ni publicar una revisión, ni relanzar
  # después de un escalate, ni nada de "Must ask first". Cada documento dice el alcance, y ninguno vuelve a habilitar publicar.
  DOCS="$RAIZ/.claude/skills/encargado/SKILL.md $RAIZ/.claude/skills/coordinador/SKILL.md $RAIZ/docs/decisions/kit/ADR-010-coordinador-above-the-encargados.md $RAIZ/docs/decisions/kit/ADR-009-encargado-an-orca-bot-per-project.md $RAIZ/AGENTS.md"
  for f in $DOCS; do
    grep -qF "only to launch" "$f"; tap_check $? "alcance del «sí» reenviado: dice que vale solo para lanzar" "${f#"$RAIZ"/}"
    tap_run out 0 python3 "$TMP/alcance.py" en "$f"; [ -z "$out" ]; tap_check $? "alcance del «sí» reenviado: ninguna línea lo habilita para publicar" "${f#"$RAIZ"/}"
  done
  grep -qF "coordinador.txt" "$RAIZ/.claude/skills/encargado/SKILL.md"; tap_check $? "skill encargado: el coordinador sale de coordinador.txt"
  grep -qF "in the thread of a handoff" "$RAIZ/.claude/skills/encargado/SKILL.md"; tap_check $? "skill encargado: la cita es un reply en el hilo de un handoff"
  grep -qF "\`from\`" "$RAIZ/.claude/skills/encargado/SKILL.md"; tap_check $? "skill encargado: mira el campo from, no el texto"
  grep -qF -- "--coordinador" "$RAIZ/.claude/skills/encargado/SKILL.md"; tap_check $? "skill encargado: dice cómo se registra el coordinador"
  # Las condiciones que deciden quién puede lanzar: una frase por condición (borrar una tiene que poner rojo).
  ENC="$RAIZ/.claude/skills/encargado/SKILL.md"
  grep -qF "\`coordinador.txt\` exists in your home and names a bot" "$ENC"; tap_check $? "skill encargado: condición 1, coordinador.txt existe y nombra un bot"
  grep -qF "Without that file you accept no relayed «yes»" "$ENC"; tap_check $? "skill encargado: sin coordinador.txt no acepta ningún «sí» reenviado"
  grep -qF "is the bot of \`coordinador.txt\`" "$ENC"; tap_check $? "skill encargado: condición 3, el from es el bot de coordinador.txt"
  grep -qF "which Orca sets (never what its text claims)" "$ENC"; tap_check $? "skill encargado: condición 3, el from lo pone Orca y no el texto"
  grep -qF "the proposal it answers is the one you made when answering that handoff" "$ENC"; tap_check $? "skill encargado: condición 2, responde a la propuesta de ese handoff"
  grep -qF "one \`MEMORY.md\` line per open handoff" "$ENC"; tap_check $? "skill encargado: escribe una línea de MEMORY.md por handoff abierto"
  # Dar de baja el coordinador: borrar coordinador.txt o correr con otro bot (sin flag --no-coordinador).
  for f in README.md README.es.md; do
    grep -qF "delete \`coordinador.txt\`" "$RAIZ/$f" || grep -qF "borrá \`coordinador.txt\`" "$RAIZ/$f"; tap_check $? "docs: cómo dar de baja un coordinador" "$f"
  done
  grep -qF "## Amendment 2026-12-17 (#417)" "$RAIZ/docs/decisions/kit/ADR-009-encargado-an-orca-bot-per-project.md"; tap_check $? "ADR-009: tiene la enmienda de D3"
fi

# 441. Las reglas del rol van a SOUL.md desde el instalador (kit/ADR-012 D7, D3): el bloque que da `sync-rules --role` en el SHA
# del rules.lock del checkout, más las propias del proyecto. Un repo de reglas local, sin red.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
regla() { # regla <id> <status> <applies_to> <scope> <texto>
  mkdir -p "$TMP/reglas/rules"
  printf -- '---\nid: %s\nstatus: %s\norigin: observed\napplies_to: %s\nscope: %s\nclasses: []\nseverity: fix\naccepted: 2026-11-01\n---\n%s\n' "$1" "$2" "$3" "$4" "$5" >"$TMP/reglas/rules/$1.md"
}
git init -q -b main "$TMP/reglas"
printf -- '- id: pr-metadata\n  description: x\n' >"$TMP/reglas/classes.yml"
regla todos accepted '"*"' '"*"' "Regla general v1."
regla enc-uno accepted "[encargado]" '"*"' "Regla del encargado."
regla coord-uno accepted "[coordinador]" '"*"' "Regla del coordinador."
regla impl-uno accepted "[implementer]" '"*"' "Regla del implementer."
regla propuesta proposed '"*"' '"*"' "Regla propuesta."
regla vieja deprecated '"*"' '"*"' "Regla retirada."
regla de-otro accepted '"*"' "[otro-proyecto]" "Regla de otro proyecto."
tap_run out 0 git -C "$TMP/reglas" add -A
tap_run out 0 git -C "$TMP/reglas" commit -qm v1
tap_run SHA1 0 git -C "$TMP/reglas" rev-parse HEAD
regla todos accepted '"*"' '"*"' "Regla general v2."
tap_run out 0 git -C "$TMP/reglas" add -A
tap_run out 0 git -C "$TMP/reglas" commit -qm v2
tap_run SHA2 0 git -C "$TMP/reglas" rev-parse HEAD

CON="$TMP/kit con reglas"
cp -R "$KIT" "$CON"
cp "$RAIZ/scripts/agents/sync-rules" "$CON/scripts/agents/sync-rules"
INST41="$CON/scripts/agents/install-coordinador.sh"
mkdir -p "$CON/.barrilete/rules"
printf 'repo=o/reglas\nsha=%s\n' "$SHA1" >"$CON/.barrilete/rules.lock"
printf -- '---\nid: propia\nstatus: accepted\napplies_to: "*"\nscope: "*"\n---\nRegla propia del proyecto.\n' >"$CON/.barrilete/rules/propia.md"
CASA41="$TMP/casa-reglas"
nueva_casa "$CASA41"
tap_run out 0 "$INST41" --home "$CASA41" --project poncho --rules-url "$TMP/reglas"
[ "$TAP_RC" = 0 ]; tap_check $? "441 reglas: instala con rules.lock y termina con 0" "status $TAP_RC: $out"
grep -qF 'Regla general v1. (`todos`)' "$CASA41/SOUL.md"; tap_check $? "441 reglas: SOUL.md trae las reglas generales del SHA del lock"
grep -qF 'Regla del coordinador. (`coord-uno`)' "$CASA41/SOUL.md"; tap_check $? "441 reglas: SOUL.md trae las reglas del rol coordinador"
grep -qF 'Regla propia del proyecto. (`propia`)' "$CASA41/SOUL.md"; tap_check $? "441 reglas: SOUL.md trae las reglas propias del proyecto"
grep -qF "o/reglas@$SHA1" "$CASA41/SOUL.md"; tap_check $? "441 reglas: el marcador dice el SHA del lock"
grep -qF 'Lo que escribió la persona.' "$CASA41/SOUL.md"; tap_check $? "441 reglas: SOUL.md conserva lo que había"
for id in enc-uno impl-uno propuesta vieja de-otro; do
  tap_run n 0 python3 "$TMP/cuenta.py" "(\`$id\`)" "$CASA41/SOUL.md"
  [ "$n" = 0 ]; tap_check $? "441 reglas: no entra una regla de otro rol, no accepted o de otro proyecto" "$id"
done
# El mismo filtro que sync-rules: SOUL.md contiene, tal cual, el bloque que imprime `sync-rules --role coordinador`.
tap_run bloque 0 python3 "$CON/scripts/agents/sync-rules" --root "$CON" --url "$TMP/reglas" --role coordinador
tap_run out 0 python3 -c 'import sys; print(sys.argv[1] in open(sys.argv[2], encoding="utf-8").read())' "$bloque" "$CASA41/SOUL.md"
[ "$out" = True ]; tap_check $? "441 reglas: SOUL.md lleva exactamente el bloque de sync-rules --role coordinador" "$bloque"
# Idempotente.
cp "$CASA41/SOUL.md" "$TMP/soul-antes"
tap_run out 0 "$INST41" --home "$CASA41" --project poncho --rules-url "$TMP/reglas"
cmp -s "$CASA41/SOUL.md" "$TMP/soul-antes"; tap_check $? "441 reglas: correrlo dos veces no cambia SOUL.md"
# Mover el lock actualiza el bloque.
printf 'repo=o/reglas\nsha=%s\n' "$SHA2" >"$CON/.barrilete/rules.lock"
tap_run out 0 "$INST41" --home "$CASA41" --project poncho --rules-url "$TMP/reglas"
grep -qF 'Regla general v2.' "$CASA41/SOUL.md"; tap_check $? "441 reglas: con el lock en v2, SOUL.md trae la v2"
tap_run n 0 python3 "$TMP/cuenta.py" 'Regla general v1.' "$CASA41/SOUL.md"
[ "$n" = 0 ]; tap_check $? "441 reglas: con el lock en v2 no queda la v1"
tap_run n 0 python3 "$TMP/cuenta.py" "rules:begin" "$CASA41/SOUL.md"
[ "$n" = 1 ]; tap_check $? "441 reglas: queda un solo bloque de reglas" "veces: $n"
# Sin red de seguridad: un lock que no se puede leer no instala nada (cierra cerrado).
printf 'repo=o/reglas\nsha=%s\n' "0000000000000000000000000000000000000000" >"$CON/.barrilete/rules.lock"
cp "$CASA41/SOUL.md" "$TMP/soul-antes"
tap_run out 67 "$INST41" --home "$CASA41" --project poncho --rules-url "$TMP/reglas"
[ "$TAP_RC" = 67 ]; tap_check $? "441 reglas: un lock que no se puede leer termina con 67" "status $TAP_RC: $out"
cmp -s "$CASA41/SOUL.md" "$TMP/soul-antes"; tap_check $? "441 reglas: un lock que no se puede leer no cambia SOUL.md"
# dry-run: lo dice y no escribe.
printf 'repo=o/reglas\nsha=%s\n' "$SHA1" >"$CON/.barrilete/rules.lock"
CASA42="$TMP/casa-reglas-dry"; nueva_casa "$CASA42"
tap_run out 0 "$INST41" --home "$CASA42" --project poncho --rules-url "$TMP/reglas" --dry-run
grep -qF "rules block" <<<"$out"; tap_check $? "441 reglas: dry-run dice que escribiría el bloque de reglas" "$out"
grep -qF "(o/reglas@$SHA1)" <<<"$out"; tap_check $? "441 reglas: dry-run nombra la versión de las reglas (repo@sha del lock)" "$out"
tap_run n 0 python3 "$TMP/cuenta.py" 'rules:begin' "$CASA42/SOUL.md"
[ "$n" = 0 ]; tap_check $? "441 reglas: dry-run no escribe el bloque"
# Sin rules.lock (el KIT de arriba no tiene): instala sin bloque, avisa, y no deja uno viejo.
CASA43="$TMP/casa-sin-lock"; nueva_casa "$CASA43"
tap_run out 0 "$INST" --home "$CASA43" --project poncho
[ "$TAP_RC" = 0 ]; tap_check $? "441 sin rules.lock: instala y termina con 0" "status $TAP_RC: $out"
grep -qF "rules.lock" <<<"$out"; tap_check $? "441 sin rules.lock: avisa que no hay reglas que copiar" "$out"
tap_run n 0 python3 "$TMP/cuenta.py" 'rules:begin' "$CASA43/SOUL.md"
[ "$n" = 0 ]; tap_check $? "441 sin rules.lock: SOUL.md no lleva bloque de reglas"

# 443. El índice de la memoria compartida va a SOUL.md y la copia del repo a memory-repo/ (kit/ADR-012 D7, D8).
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/memory-fixture.sh"
crear_memoria "$TMP/memoria"
cp "$RAIZ/scripts/agents/memory-index" "$CON/scripts/agents/memory-index"
printf 'repo=o/reglas\nsha=%s\n' "$SHA1" >"$CON/.barrilete/rules.lock"
candado "$CON" "$MEM1"
CASA51="$TMP/casa-memoria"; nueva_casa "$CASA51"
inst443() { tap_run out "$1" "$INST41" --home "$2" --project poncho --rules-url "$TMP/reglas" --memory-url "$TMP/memoria" "${@:3}"; }
inst443 0 "$CASA51"
[ "$TAP_RC" = 0 ]; tap_check $? "443 coordinador: instala con memory.lock y termina con 0" "status $TAP_RC: $out"
grep -qxF -- '- `uno` (decision): Primera línea de uno.' "$CASA51/SOUL.md"; tap_check $? "443 coordinador: SOUL.md trae el índice"
grep -qF "$CASA51/memory-repo/barrilete/<id>.md" "$CASA51/SOUL.md"; tap_check $? "443 coordinador: SOUL.md dice dónde está la copia"
[ -f "$CASA51/memory-repo/barrilete/uno.md" ] && [ ! -e "$CASA51/memory-repo/barrilete/tres.md" ]; tap_check $? "469 coordinador: deja la copia del SHA del lock"
cp "$CASA51/SOUL.md" "$TMP/soul-antes"
inst443 0 "$CASA51"
cmp -s "$CASA51/SOUL.md" "$TMP/soul-antes"; tap_check $? "443 coordinador: correrlo dos veces no cambia SOUL.md"
candado "$CON" "$MEM2"
inst443 0 "$CASA51"
grep -qF -- '- `tres` (convention): Primera línea de tres.' "$CASA51/SOUL.md"; tap_check $? "443 coordinador: mover el lock actualiza el índice"
candado "$CON" 0000000000000000000000000000000000000000
cp "$CASA51/SOUL.md" "$TMP/soul-antes"
inst443 67 "$CASA51"
[ "$TAP_RC" = 67 ]; tap_check $? "443 coordinador: un memory.lock que no se puede leer termina con 67" "status $TAP_RC: $out"
cmp -s "$CASA51/SOUL.md" "$TMP/soul-antes"; tap_check $? "443 coordinador: un memory.lock que no se puede leer no cambia SOUL.md"
candado "$CON" "$MEM1"
CASA52="$TMP/casa-memoria-dry"; nueva_casa "$CASA52"
inst443 0 "$CASA52" --dry-run
grep -qF "(o/memoria@$MEM1)" <<<"$out"; tap_check $? "443 coordinador: dry-run nombra la versión de la memoria" "$out"
[ ! -e "$CASA52/memory-repo" ]; tap_check $? "443 coordinador: dry-run no copia el repo"
# Trabajo local en memory-repo/: el instalador no lo borra.
CL="$TMP/casa-local"; nueva_casa "$CL"
inst443 0 "$CL"
printf 'mío\n' >"$CL/memory-repo/barrilete/nota.md"
inst443 65 "$CL"
[ "$TAP_RC" = 65 ]; tap_check $? "443 coordinador: una copia con trabajo local no se reemplaza" "status $TAP_RC: $out"
[ -f "$CL/memory-repo/barrilete/nota.md" ]; tap_check $? "443 coordinador: el archivo local sigue ahí"
# 469. El instalador no escribe nada si el índice pasa el límite, y reemplaza la copia de antes por la de solo el proyecto.
cp "$RAIZ/scripts/agents/memory-index" "$CON/scripts/agents/memory-index"
rama469 "$TMP/memoria" coordinador-linea; hecho_de_linea "$TMP/memoria" largo 301; sube469 "$TMP/memoria"; LINEA469=$SHA469
rama469 "$TMP/memoria" coordinador-bloque; rellenar "$TMP/memoria" 17000; sube469 "$TMP/memoria"; BLOQUE469=$SHA469
for limite in "$LINEA469" "$BLOQUE469"; do
  L469="$TMP/casa-limite-$limite"; nueva_casa "$L469"; cp "$L469/SOUL.md" "$TMP/soul-limite"
  candado "$CON" "$limite"
  inst443 67 "$L469"
  [ "$TAP_RC" = 67 ]; tap_check $? "469 coordinador: un índice pasado de tamaño termina con 67" "status $TAP_RC"
  [ "$TAP_RC" = 67 ] && cmp -s "$L469/SOUL.md" "$TMP/soul-limite"; tap_check $? "469 coordinador: un índice pasado de tamaño no toca SOUL.md"
  [ "$TAP_RC" = 67 ] && [ ! -e "$L469/memory-repo" ] && [ ! -e "$L469/skills/rotate-room-chat" ]; tap_check $? "469 coordinador: un índice pasado de tamaño no escribe nada más"
done
candado "$CON" "$MEM1"
V469="$TMP/casa-vieja"; nueva_casa "$V469"
copia_vieja "$V469/memory-repo" "$TMP/memoria" "$MEM1"
inst443 0 "$V469"
[ "$TAP_RC" = 0 ]; tap_check $? "469 coordinador: una copia de antes sin trabajo local se reemplaza" "status $TAP_RC: $out"
[ -f "$V469/memory-repo/barrilete/uno.md" ] && [ ! -e "$V469/memory-repo/poncho" ] && [ ! -e "$V469/memory-repo/.git" ]; tap_check $? "469 coordinador: queda solo la carpeta del proyecto"
cuantos_con 'Hecho de otro proyecto.' "$V469/memory-repo"
[ -f "$V469/memory-repo/barrilete/uno.md" ] && [ "$n" = 0 ]; tap_check $? "469 coordinador: la copia nueva no guarda hechos de otro proyecto" "veces: $n"
for toque in editado nuevo commit rama; do
  V469="$TMP/casa-vieja-$toque"; nueva_casa "$V469"
  copia_vieja "$V469/memory-repo" "$TMP/memoria" "$MEM1"
  ensucia_vieja "$V469/memory-repo" "$toque"
  inst443 65 "$V469"
  [ "$TAP_RC" = 65 ] && queda_vieja "$V469/memory-repo" "$toque"; tap_check $? "469 coordinador: una copia de antes con trabajo local no se reemplaza" "$toque: status $TAP_RC: $out"
done
rm "$CON/.barrilete/memory.lock"
inst443 0 "$CASA51"
grep -qF 'memory.lock' <<<"$out"; tap_check $? "443 coordinador sin memory.lock: avisa" "$out"
tap_run n 0 python3 "$TMP/cuenta.py" 'memory:begin' "$CASA51/SOUL.md"
[ "$n" = 0 ]; tap_check $? "443 coordinador sin memory.lock: la sección va sin índice"

# 443. --help prints the whole header: every comment line from line 2 up to the first line of code, and nothing else.
header=$(awk 'NR==1{next} !/^#/{exit} {sub(/^# ?/, ""); print}' "$INST")
tap_run out 0 "$INST" --help
[ "$out" = "$header" ]; tap_check $? "443 coordinador: --help prints the whole header" "last line: ${out##*$'\n'}"

tap_done

tap_done
