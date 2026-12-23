#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2319,SC2016  # out lo asigna tap_run; el $? de una aserción es el de la aserción; los backticks de las reglas son texto
# Tests de scripts/agents/install-encargado.sh: instala el encargado en la casa de un bot de Orca (ADR-009 D7, D9, #394).
# Todo pasa en carpetas temporales: una casa de bot falsa y un checkout falso con la skill y guardrails.py del kit.
# La ruta del checkout lleva un espacio y un apóstrofo, para probar las comillas del hook.
# Uso: bash scripts/agents/test-install-encargado.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
INST="$RAIZ/scripts/agents/install-encargado.sh"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-install-encargado-XXXXXX")
TMP=$(cd "$TMP" && pwd -P)
# shellcheck disable=SC2016  # se expande al salir, no ahora
tap_at_exit 'chmod -R u+w "$TMP"; rm -rf "$TMP"'

# Un checkout del proyecto: un repo git con la skill encargado y guardrails.py del kit.
REPO="$TMP/mi proyecto o'neil"
mkdir -p "$REPO/.claude/skills" "$REPO/scripts/agents"
cp -R "$RAIZ/.claude/skills/encargado" "$REPO/.claude/skills/encargado"
cp -R "$RAIZ/.claude/skills/rotate-room-chat" "$REPO/.claude/skills/rotate-room-chat"
cp "$RAIZ/scripts/agents/guardrails.py" "$REPO/scripts/agents/guardrails.py"
git -C "$REPO" init -q

# nueva_casa <dir>: una casa de bot como la que crea Orca (bot.json, SOUL.md, AGENTS.md, CLAUDE.md y los symlinks de skills).
nueva_casa() {
  mkdir -p "$1/skills" "$1/memory" "$1/.claude" "$1/.agents"
  ln -s "$1/skills" "$1/.claude/skills"
  ln -s "$1/skills" "$1/.agents/skills"
  printf '{"id":"x","name":"Encargado prueba","agent":"claude"}\n' >"$1/bot.json"
  printf '# Encargado prueba\n\nLo que escribió la persona.\n' >"$1/SOUL.md"
  printf 'agents de orca\n' >"$1/AGENTS.md"
  printf 'claude de orca\n' >"$1/CLAUDE.md"
}
GUARD="$REPO/scripts/agents/guardrails.py"

# Instala en una casa nueva: la skill, la sección de SOUL.md y el hook de guardrails.
CASA="$TMP/casa"
nueva_casa "$CASA"
printf '{"_mio": 1, "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "echo otro"}]}]}}\n' >"$CASA/.claude/settings.json"
tap_run out 0 "$INST" --home "$CASA" --root "$REPO" --project demo
[ "$TAP_RC" = 0 ]; tap_check $? "instala: termina con 0" "$out"
tap_run out 0 python3 -c 'import os,sys; a,b=sys.argv[1:]; print(os.path.isfile(b) and open(a,"rb").read()==open(b,"rb").read())' "$REPO/.claude/skills/encargado/SKILL.md" "$CASA/skills/encargado/SKILL.md"
[ "$out" = True ]; tap_check $? "instala: copia la skill a skills/encargado"
[ -f "$CASA/.claude/skills/encargado/SKILL.md" ]; tap_check $? "instala: la skill se ve por .claude/skills"
grep -qF "Lo que escribió la persona." "$CASA/SOUL.md"; tap_check $? "instala: SOUL.md conserva lo que había"
grep -qF "$REPO" "$CASA/SOUL.md"; tap_check $? "instala: SOUL.md nombra el checkout del proyecto"
grep -qF "demo" "$CASA/SOUL.md"; tap_check $? "instala: SOUL.md nombra el proyecto"
grep -qF "encargado" "$CASA/SOUL.md"; tap_check $? "instala: SOUL.md nombra la skill encargado"
# La skill para rotar el chat de sala (#426) va con la del rol, con su pending.py y su context.py.
tap_run out 0 python3 -c 'import os,sys; a,b=sys.argv[1:]; print(os.path.isfile(b) and open(a,"rb").read()==open(b,"rb").read())' "$REPO/.claude/skills/rotate-room-chat/SKILL.md" "$CASA/skills/rotate-room-chat/SKILL.md"
[ "$out" = True ]; tap_check $? "instala: copia la skill rotate-room-chat"
[ -f "$CASA/.claude/skills/rotate-room-chat/pending.py" ]; tap_check $? "instala: rotate-room-chat lleva pending.py y se ve por .claude/skills"
[ -f "$CASA/skills/rotate-room-chat/context.py" ]; tap_check $? "instala: rotate-room-chat lleva context.py"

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
tap_run out 0 python3 "$TMP/hooks.py" "$CASA/.claude/settings.json"
grep -qF "$GUARD" <<<"$out"; tap_check $? "instala: el hook de guardrails apunta a la ruta absoluta del checkout" "$out"
grep -qF "echo otro" <<<"$out"; tap_check $? "instala: conserva los otros hooks del settings.json"
tap_run out 0 python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("_mio"))' "$CASA/.claude/settings.json"
[ "$out" = 1 ]; tap_check $? "instala: conserva las otras claves del settings.json"
grep -qF '"Encargado prueba"' "$CASA/bot.json"; tap_check $? "instala: no toca AGENTS.md, CLAUDE.md ni bot.json" bot.json
grep -qx 'agents de orca' "$CASA/AGENTS.md"; tap_check $? "instala: no toca AGENTS.md, CLAUDE.md ni bot.json" AGENTS.md
grep -qx 'claude de orca' "$CASA/CLAUDE.md"; tap_check $? "instala: no toca AGENTS.md, CLAUDE.md ni bot.json" CLAUDE.md

# Correrlo dos veces no duplica nada.
tap_run out 0 "$INST" --home "$CASA" --root "$REPO" --project demo
[ "$TAP_RC" = 0 ]; tap_check $? "dos veces: termina con 0" "$out"
tap_run out 0 python3 "$TMP/hooks.py" "$CASA/.claude/settings.json"
printf '%s\n' "$out" >"$TMP/hooks-2.txt"
tap_run n 0 python3 "$TMP/cuenta.py" "$GUARD" "$TMP/hooks-2.txt"
[ "$n" = 1 ]; tap_check $? "dos veces: un solo hook de guardrails" "hooks: $n"
tap_run n 0 python3 "$TMP/cuenta.py" "$REPO" "$CASA/SOUL.md"
[ "$n" = 1 ]; tap_check $? "dos veces: una sola sección en SOUL.md" "veces: $n"
tap_run n 0 python3 "$TMP/cuenta.py" "Lo que escribió la persona." "$CASA/SOUL.md"
[ "$n" = 1 ]; tap_check $? "dos veces: SOUL.md conserva lo que había una vez" "veces: $n"
[ ! -e "$CASA/skills/encargado/encargado" ]; tap_check $? "dos veces: no anida la skill dentro de sí misma"
[ ! -e "$CASA/skills/rotate-room-chat/rotate-room-chat" ]; tap_check $? "dos veces: no anida rotate-room-chat dentro de sí misma"
[ -f "$CASA/skills/rotate-room-chat/SKILL.md" ]; tap_check $? "dos veces: rotate-room-chat sigue instalada"

# Si no puede escribir el settings.json, falla y no deja nada a medias: ni skill ni sección en SOUL.md.
CASA2="$TMP/casa-ro"
nueva_casa "$CASA2"
cp "$CASA2/SOUL.md" "$TMP/soul-antes"
if [ "$(id -u)" = 0 ]; then
  for c in "sin settings.json: termina con 73" "sin settings.json: no instala la skill" "sin settings.json: no instala rotate-room-chat" "sin settings.json: no toca SOUL.md" "sin settings.json: no deja un settings.json"; do
    tap_skip "$c" "corre como root: chmod no impide escribir"
  done
else
  chmod a-w "$CASA2/.claude"
  tap_run out 73 "$INST" --home "$CASA2" --root "$REPO" --project demo
  chmod u+w "$CASA2/.claude"
  [ "$TAP_RC" = 73 ]; tap_check $? "sin settings.json: termina con 73" "status $TAP_RC: $out"
  [ ! -e "$CASA2/skills/encargado" ]; tap_check $? "sin settings.json: no instala la skill"
  [ ! -e "$CASA2/skills/rotate-room-chat" ]; tap_check $? "sin settings.json: no instala rotate-room-chat"
  cmp -s "$TMP/soul-antes" "$CASA2/SOUL.md"; tap_check $? "sin settings.json: no toca SOUL.md"
  [ ! -e "$CASA2/.claude/settings.json" ]; tap_check $? "sin settings.json: no deja un settings.json"
fi

# Un settings.json que no es JSON: falla sin pisarlo y sin instalar nada.
CASA3="$TMP/casa-json"
nueva_casa "$CASA3"
printf '{ esto no es json\n' >"$CASA3/.claude/settings.json"
tap_run out 65 "$INST" --home "$CASA3" --root "$REPO" --project demo
[ "$TAP_RC" = 65 ]; tap_check $? "settings.json roto: termina con 65" "status $TAP_RC: $out"
grep -qxF '{ esto no es json' "$CASA3/.claude/settings.json"; tap_check $? "settings.json roto: no lo pisa"
[ ! -e "$CASA3/skills/encargado" ]; tap_check $? "settings.json roto: no instala la skill"

# --dry-run muestra qué haría y no escribe nada.
CASA4="$TMP/casa-dry"
nueva_casa "$CASA4"
cp "$CASA4/SOUL.md" "$TMP/soul-dry-antes"
tap_run antes 0 find "$CASA4" -print
tap_run out 0 "$INST" --home "$CASA4" --root "$REPO" --project demo --dry-run
[ "$TAP_RC" = 0 ]; tap_check $? "dry-run: termina con 0" "$out"
grep -qF "$CASA4/.claude/settings.json" <<<"$out"; tap_check $? "dry-run: dice qué settings.json escribiría" "$out"
grep -qF "$CASA4/skills/encargado" <<<"$out"; tap_check $? "dry-run: dice dónde copiaría la skill" "$out"
grep -qF "$CASA4/skills/rotate-room-chat" <<<"$out"; tap_check $? "dry-run: dice dónde copiaría rotate-room-chat" "$out"
tap_run despues 0 find "$CASA4" -print
[ "$antes" = "$despues" ]; tap_check $? "dry-run: no crea ni borra archivos"
[ ! -e "$CASA4/.claude/settings.json" ]; tap_check $? "dry-run: no escribe settings.json"
cmp -s "$TMP/soul-dry-antes" "$CASA4/SOUL.md"; tap_check $? "dry-run: no toca SOUL.md"

# Lo que no es una casa de bot o un checkout sin la skill: no escribe nada.
mkdir "$TMP/no-casa"
tap_run out 64 "$INST" --home "$TMP/no-casa" --root "$REPO" --project demo
[ "$TAP_RC" = 64 ]; tap_check $? "sin bot.json: no es una casa de bot, termina con 64" "status $TAP_RC: $out"
[ ! -e "$TMP/no-casa/skills" ]; tap_check $? "sin bot.json: no escribe nada"
REPO2="$TMP/sin-skill"
mkdir -p "$REPO2/scripts/agents"
cp "$RAIZ/scripts/agents/guardrails.py" "$REPO2/scripts/agents/guardrails.py"
git -C "$REPO2" init -q
CASA5="$TMP/casa-sin-skill"
nueva_casa "$CASA5"
tap_run out 66 "$INST" --home "$CASA5" --root "$REPO2" --project demo
[ "$TAP_RC" = 66 ]; tap_check $? "checkout sin la skill (modo --small): termina con 66" "status $TAP_RC: $out"
[ ! -e "$CASA5/.claude/settings.json" ]; tap_check $? "checkout sin la skill: no escribe settings.json"
# Un checkout con la skill del rol pero sin rotate-room-chat: 66, sin escribir nada (la skill de rotar no es opcional).
REPO4="$TMP/sin-rotar"
mkdir -p "$REPO4/.claude/skills" "$REPO4/scripts/agents"
cp -R "$RAIZ/.claude/skills/encargado" "$REPO4/.claude/skills/encargado"
cp "$RAIZ/scripts/agents/guardrails.py" "$REPO4/scripts/agents/guardrails.py"
git -C "$REPO4" init -q
CASA_SR="$TMP/casa-sin-rotar"
nueva_casa "$CASA_SR"
tap_run out 66 "$INST" --home "$CASA_SR" --root "$REPO4" --project demo
[ "$TAP_RC" = 66 ]; tap_check $? "checkout sin rotate-room-chat: termina con 66" "status $TAP_RC: $out"
[ ! -e "$CASA_SR/.claude/settings.json" ]; tap_check $? "checkout sin rotate-room-chat: no escribe settings.json"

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
CASA_FS="$TMP/casa-falla-soul"
nueva_casa "$CASA_FS"
mkdir -p "$CASA_FS/skills/rotate-room-chat"
printf 'vieja\n' >"$CASA_FS/skills/rotate-room-chat/SKILL.md"
cp "$CASA_FS/SOUL.md" "$TMP/soul-falla-antes"
tap_run out 73 env PYTHONPATH="$TMP/falla-soul" "$INST" --home "$CASA_FS" --root "$REPO" --project demo
[ "$TAP_RC" = 73 ]; tap_check $? "falla un paso posterior: termina con 73" "status $TAP_RC: $out"
[ -f "$CASA_FS/skills/rotate-room-chat/SKILL.md" ] && grep -qx vieja "$CASA_FS/skills/rotate-room-chat/SKILL.md"; tap_check $? "falla un paso posterior: vuelve la rotate-room-chat anterior"
[ ! -e "$CASA_FS/skills/rotate-room-chat/pending.py" ]; tap_check $? "falla un paso posterior: no queda la rotate-room-chat nueva"
[ -z "$(find "$CASA_FS/skills" -maxdepth 1 -name '.encargado-*')" ]; tap_check $? "falla un paso posterior: no deja carpetas temporales"
[ ! -e "$CASA_FS/.claude/settings.json" ]; tap_check $? "falla un paso posterior: saca el settings.json que escribió"
cmp -s "$TMP/soul-falla-antes" "$CASA_FS/SOUL.md"; tap_check $? "falla un paso posterior: no toca SOUL.md"

# El hook que quedó en la casa, corrido como lo corre Claude Code (con el JSON del comando por stdin), desde la casa.
# guardrails.py del checkout falso no tiene learning.py al lado: no deja eventos fuera del tmp.
tap_run out 0 python3 "$TMP/hooks.py" "$CASA/.claude/settings.json"
printf '%s\n' "$out" | grep -F "kit/ADR-009 D9" >"$TMP/hook.sh"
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
cp "$GUARD" "$GUARD.bien"
printf 'import sys\nsys.exit(1)\n' >"$GUARD"
tap_run out 2 bash "$TMP/hook.sh" <"$TMP/in.json"
mv "$GUARD.bien" "$GUARD"
[ "$TAP_RC" = 2 ]; tap_check $? "hook: si guardrails.py termina con otro código, bloquea" "status $TAP_RC: $out"

# Una ruta hostil: el nombre del checkout no se ejecuta nunca, ni al instalar ni en el hook.
REPO3="$TMP/raro \$(touch $TMP/pwned) \`touch $TMP/pwned2\` \"x\""
mkdir -p "$REPO3/.claude/skills" "$REPO3/scripts/agents"
cp -R "$RAIZ/.claude/skills/encargado" "$REPO3/.claude/skills/encargado"
cp -R "$RAIZ/.claude/skills/rotate-room-chat" "$REPO3/.claude/skills/rotate-room-chat"
cp "$RAIZ/scripts/agents/guardrails.py" "$REPO3/scripts/agents/guardrails.py"
git -C "$REPO3" init -q
CASA6="$TMP/casa-rara"
nueva_casa "$CASA6"
tap_run out 0 "$INST" --home "$CASA6" --root "$REPO3"
[ "$TAP_RC" = 0 ]; tap_check $? "ruta hostil: instala" "$out"
tap_run out 0 python3 "$TMP/hooks.py" "$CASA6/.claude/settings.json"
printf '%s\n' "$out" | grep -F "kit/ADR-009 D9" >"$TMP/hook6.sh"
entrada "gh pr merge 12"
tap_run out 2 bash "$TMP/hook6.sh" <"$TMP/in.json"
[ "$TAP_RC" = 2 ]; tap_check $? "ruta hostil: el hook encuentra guardrails.py y bloquea" "status $TAP_RC: $out"
[ ! -e "$TMP/pwned" ] && [ ! -e "$TMP/pwned2" ]; tap_check $? "ruta hostil: no ejecuta nada del nombre"

# Un worktree del proyecto no es el checkout principal: el hook apuntaría a una carpeta que se borra.
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$REPO" worktree add -q --detach "$TMP/un-worktree"
CASA7="$TMP/casa-wt"
nueva_casa "$CASA7"
tap_run out 64 "$INST" --home "$CASA7" --root "$TMP/un-worktree"
[ "$TAP_RC" = 64 ]; tap_check $? "worktree: no es el checkout principal, termina con 64" "status $TAP_RC: $out"
[ ! -e "$CASA7/.claude/settings.json" ]; tap_check $? "worktree: no escribe nada"

# SOUL.md con una marca de fin suelta antes de la sección: dos corridas dejan una sola sección.
CASA8="$TMP/casa-marca"
nueva_casa "$CASA8"
printf '# Encargado\n\nUna nota: <!-- encargado:end -->\n' >"$CASA8/SOUL.md"
tap_run out 0 "$INST" --home "$CASA8" --root "$REPO" --project demo
tap_run out 0 "$INST" --home "$CASA8" --root "$REPO" --project demo
tap_run n 0 python3 "$TMP/cuenta.py" "<!-- encargado:begin -->" "$CASA8/SOUL.md"
[ "$n" = 1 ]; tap_check $? "SOUL.md: una marca de fin suelta antes no duplica la sección" "veces: $n"
grep -qF "Una nota: <!-- encargado:end -->" "$CASA8/SOUL.md"; tap_check $? "SOUL.md: conserva la línea con la marca suelta"

# Un --project con una marca de la sección: se rechaza sin escribir.
CASA9="$TMP/casa-proyecto"
nueva_casa "$CASA9"
tap_run out 64 "$INST" --home "$CASA9" --root "$REPO" --project "x <!-- encargado:end --> y"
[ "$TAP_RC" = 64 ]; tap_check $? "proyecto con una marca: termina con 64" "status $TAP_RC: $out"
[ ! -e "$CASA9/.claude/settings.json" ]; tap_check $? "proyecto con una marca: no escribe nada"

# Un SOUL.md que no es UTF-8, o que es un symlink: falla con 65 sin escribir nada.
CASA10="$TMP/casa-latin1"
nueva_casa "$CASA10"
printf '# Encargado\n\nacci\363n\n' >"$CASA10/SOUL.md"
tap_run out 65 "$INST" --home "$CASA10" --root "$REPO" --project demo
[ "$TAP_RC" = 65 ]; tap_check $? "SOUL.md no UTF-8: termina con 65" "status $TAP_RC: $out"
[ ! -e "$CASA10/.claude/settings.json" ]; tap_check $? "SOUL.md no UTF-8: no escribe nada"
CASA11="$TMP/casa-link"
nueva_casa "$CASA11"
mv "$CASA11/SOUL.md" "$TMP/soul-de-otro.md"
ln -s "$TMP/soul-de-otro.md" "$CASA11/SOUL.md"
tap_run out 65 "$INST" --home "$CASA11" --root "$REPO" --project demo
[ "$TAP_RC" = 65 ]; tap_check $? "SOUL.md symlink: termina con 65" "status $TAP_RC: $out"
[ -L "$CASA11/SOUL.md" ]; tap_check $? "SOUL.md symlink: lo deja como estaba"

# Un SOUL.md con la marca de inicio y sin la de fin (la persona la citó): 65, sin agregar otra sección.
CASA12="$TMP/casa-inicio-suelto"
nueva_casa "$CASA12"
printf '# Encargado\n\nLa marca es <!-- encargado:begin -->.\n\nMás notas.\n' >"$CASA12/SOUL.md"
cp "$CASA12/SOUL.md" "$TMP/soul-inicio-antes"
tap_run out 65 "$INST" --home "$CASA12" --root "$REPO" --project demo
[ "$TAP_RC" = 65 ]; tap_check $? "SOUL.md con inicio sin fin: termina con 65" "status $TAP_RC: $out"
cmp -s "$TMP/soul-inicio-antes" "$CASA12/SOUL.md"; tap_check $? "SOUL.md con inicio sin fin: no lo toca"
[ ! -e "$CASA12/.claude/settings.json" ]; tap_check $? "SOUL.md con inicio sin fin: no escribe nada"

# Lo que la persona escribió después de la sección sobrevive a otra corrida.
CASA13="$TMP/casa-despues"
nueva_casa "$CASA13"
tap_run out 0 "$INST" --home "$CASA13" --root "$REPO" --project demo
printf '\nNota de la persona después de la sección.\n' >>"$CASA13/SOUL.md"
tap_run out 0 "$INST" --home "$CASA13" --root "$REPO" --project demo
tap_run n 0 python3 "$TMP/cuenta.py" "Nota de la persona después de la sección." "$CASA13/SOUL.md"
[ "$n" = 1 ]; tap_check $? "SOUL.md: conserva el texto de después de la sección" "veces: $n"

# Un settings.json que es un symlink: 65, sin tocar el archivo al que apunta.
CASA14="$TMP/casa-settings-link"
nueva_casa "$CASA14"
printf '{"de": "otro"}\n' >"$TMP/settings-de-otro.json"
ln -s "$TMP/settings-de-otro.json" "$CASA14/.claude/settings.json"
tap_run out 65 "$INST" --home "$CASA14" --root "$REPO" --project demo
[ "$TAP_RC" = 65 ]; tap_check $? "settings.json symlink: termina con 65" "status $TAP_RC: $out"
grep -qxF '{"de": "otro"}' "$TMP/settings-de-otro.json"; tap_check $? "settings.json symlink: no toca el archivo al que apunta"
[ ! -e "$CASA14/skills/encargado" ]; tap_check $? "settings.json symlink: no instala la skill"

# Un settings.json que no es un objeto, o con hooks de otra forma: 65, sin pisarlo.
CASA15="$TMP/casa-lista"
nueva_casa "$CASA15"
printf '[]\n' >"$CASA15/.claude/settings.json"
tap_run out 65 "$INST" --home "$CASA15" --root "$REPO" --project demo
[ "$TAP_RC" = 65 ]; tap_check $? "settings.json no objeto: termina con 65" "status $TAP_RC: $out"
grep -qx '\[\]' "$CASA15/.claude/settings.json"; tap_check $? "settings.json no objeto: no lo pisa"
CASA16="$TMP/casa-hooks-lista"
nueva_casa "$CASA16"
printf '{"hooks": []}\n' >"$CASA16/.claude/settings.json"
tap_run out 65 "$INST" --home "$CASA16" --root "$REPO" --project demo
[ "$TAP_RC" = 65 ]; tap_check $? "hooks no objeto: termina con 65" "status $TAP_RC: $out"
CASA17="$TMP/casa-pretooluse"
nueva_casa "$CASA17"
printf '{"hooks": {"PreToolUse": {}}}\n' >"$CASA17/.claude/settings.json"
tap_run out 65 "$INST" --home "$CASA17" --root "$REPO" --project demo
[ "$TAP_RC" = 65 ]; tap_check $? "PreToolUse no lista: termina con 65" "status $TAP_RC: $out"

# Un settings.json de solo lectura: 73, sin pisarlo y sin instalar nada.
CASA18="$TMP/casa-settings-ro"
nueva_casa "$CASA18"
printf '{"_mio": 2}\n' >"$CASA18/.claude/settings.json"
chmod 0444 "$CASA18/.claude/settings.json"
if [ "$EUID" = 0 ]; then
  for c in "settings.json solo lectura: termina con 73" "settings.json solo lectura: no lo pisa" "settings.json solo lectura: no instala la skill"; do
    tap_skip "$c" "corre como root: chmod no impide escribir"
  done
else
  tap_run out 73 "$INST" --home "$CASA18" --root "$REPO" --project demo
  [ "$TAP_RC" = 73 ]; tap_check $? "settings.json solo lectura: termina con 73" "status $TAP_RC: $out"
  grep -qxF '{"_mio": 2}' "$CASA18/.claude/settings.json"; tap_check $? "settings.json solo lectura: no lo pisa"
  [ ! -e "$CASA18/skills/encargado" ]; tap_check $? "settings.json solo lectura: no instala la skill"
fi

# Un --project con un salto de línea: 64, sin escribir.
CASA19="$TMP/casa-salto"
nueva_casa "$CASA19"
tap_run out 64 "$INST" --home "$CASA19" --root "$REPO" --project $'dos\nlíneas'
[ "$TAP_RC" = 64 ]; tap_check $? "proyecto con salto de línea: termina con 64" "status $TAP_RC: $out"
[ ! -e "$CASA19/.claude/settings.json" ]; tap_check $? "proyecto con salto de línea: no escribe nada"

# Volver a instalar no deja grupos de hooks vacíos: la casa del primer caso tiene el grupo de "echo otro" y el del kit.
tap_run out 0 python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["hooks"]["PreToolUse"]))' "$CASA/.claude/settings.json"
[ "$out" = 2 ]; tap_check $? "dos veces: no deja grupos de hooks vacíos" "grupos: $out"

# --coordinador <bot>: escribe coordinador.txt (el único remitente cuyo «sí» citado acepta el encargado, ADR-010 D5).
CASA20="$TMP/casa-coord"
nueva_casa "$CASA20"
tap_run out 0 "$INST" --home "$CASA20" --root "$REPO" --project demo
[ ! -e "$CASA20/coordinador.txt" ]; tap_check $? "coordinador: sin el flag no hay coordinador.txt"
tap_run out 0 "$INST" --home "$CASA20" --root "$REPO" --project demo --coordinador "Coordinador Poncho"
[ "$TAP_RC" = 0 ]; tap_check $? "coordinador: con el flag termina con 0" "status $TAP_RC: $out"
[ "$(cat "$CASA20/coordinador.txt")" = "Coordinador Poncho" ]; tap_check $? "coordinador: coordinador.txt tiene el nombre del bot, en una línea"
tap_run out 0 "$INST" --home "$CASA20" --root "$REPO" --project demo
[ "$(cat "$CASA20/coordinador.txt")" = "Coordinador Poncho" ]; tap_check $? "coordinador: volver a instalar sin el flag deja el archivo como estaba"
tap_run out 0 "$INST" --home "$CASA20" --root "$REPO" --project demo --coordinador "Otro"
[ "$(cat "$CASA20/coordinador.txt")" = "Otro" ]; tap_check $? "coordinador: con otro nombre lo reemplaza, no lo repite"
CASA21="$TMP/casa-coord-mala"
nueva_casa "$CASA21"
tap_run out 64 "$INST" --home "$CASA21" --root "$REPO" --coordinador $'dos\nlineas'
[ "$TAP_RC" = 64 ]; tap_check $? "coordinador: un nombre con salto de línea termina con 64" "status $TAP_RC: $out"
grep -qF "one line" <<<"$out"; tap_check $? "coordinador: un nombre con salto de línea y lo explica" "$out"
tap_run out 64 "$INST" --home "$CASA21" --root "$REPO" --coordinador $'con\ttab'
[ "$TAP_RC" = 64 ]; tap_check $? "coordinador: un nombre con tab termina con 64" "status $TAP_RC: $out"
grep -qF "one line" <<<"$out"; tap_check $? "coordinador: un nombre con tab y lo explica" "$out"
tap_run out 64 "$INST" --home "$CASA21" --root "$REPO" --coordinador
[ "$TAP_RC" = 64 ]; tap_check $? "coordinador: el flag sin nombre termina con 64" "status $TAP_RC: $out"
grep -qF "needs the name" <<<"$out"; tap_check $? "coordinador: el flag sin nombre y lo explica" "$out"
tap_run out 64 "$INST" --home "$CASA21" --root "$REPO" --coordinador ""
[ "$TAP_RC" = 64 ]; tap_check $? "coordinador: el flag con nombre vacío termina con 64" "status $TAP_RC: $out"
grep -qF "needs the name" <<<"$out"; tap_check $? "coordinador: el flag con nombre vacío y lo explica" "$out"
[ ! -e "$CASA21/.claude/settings.json" ] && [ ! -e "$CASA21/coordinador.txt" ]; tap_check $? "coordinador: un nombre rechazado no escribe nada"
CASA24="$TMP/casa-coord-espacios"; mkdir -p "$CASA24"; echo '{}' > "$CASA24/bot.json"
tap_run out 64 "$INST" --home "$CASA24" --root "$REPO" --coordinador "   "
[ "$TAP_RC" = 64 ]; tap_check $? "coordinador: un nombre de solo espacios termina con 64" "status $TAP_RC: $out"
grep -qF "needs the name" <<<"$out"; tap_check $? "coordinador: un nombre de solo espacios y lo explica" "$out"
[ ! -e "$CASA24/coordinador.txt" ]; tap_check $? "coordinador: un nombre de solo espacios no escribe nada"
CASA23="$TMP/casa23"; mkdir -p "$CASA23"; echo '{}' > "$CASA23/bot.json"
tap_run out 0 "$INST" --home "$CASA23" --root "$REPO" --coordinador "  Coordinador Poncho  "
[ "$(cat "$CASA23/coordinador.txt")" = "Coordinador Poncho" ]; tap_check $? "coordinador: los espacios de los extremos se recortan antes de escribir" "$(cat "$CASA23/coordinador.txt" 2>&1)"
tap_run out 0 "$INST" --home "$CASA21" --root "$REPO" --coordinador "Coordinador Poncho" --dry-run
[ "$TAP_RC" = 0 ]; tap_check $? "coordinador: dry-run termina con 0" "status $TAP_RC: $out"
grep -qF "coordinador.txt" <<<"$out"; tap_check $? "coordinador: dry-run dice que escribiría coordinador.txt" "$out"
[ ! -e "$CASA21/coordinador.txt" ]; tap_check $? "coordinador: dry-run no lo escribe"
CASA22="$TMP/casa-coord-link"
nueva_casa "$CASA22"
printf 'otro\n' >"$TMP/destino-coord"
ln -s "$TMP/destino-coord" "$CASA22/coordinador.txt"
tap_run out 65 "$INST" --home "$CASA22" --root "$REPO" --coordinador "Coordinador Poncho"
[ "$TAP_RC" = 65 ]; tap_check $? "coordinador: coordinador.txt symlink termina con 65" "status $TAP_RC: $out"
[ "$(cat "$TMP/destino-coord")" = "otro" ] && [ ! -e "$CASA22/.claude/settings.json" ]; tap_check $? "coordinador: coordinador.txt symlink no escribe nada"
tap_run out 0 "$INST" -h
grep -qF -- "--coordinador" <<<"$out"; tap_check $? "ayuda: describe --coordinador" "$out"

# -h muestra la ayuda entera, hasta la última línea de los códigos de salida.
tap_run out 0 "$INST" -h
grep -qF "could not be written (what was there is put back)." <<<"$out"; tap_check $? "ayuda: muestra todos los códigos de salida" "$out"
! grep -qF "set -uo pipefail" <<<"$out"; tap_check $? "ayuda: no imprime el código del script" "$out"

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

CON="$TMP/proyecto con reglas"
cp -R "$REPO" "$CON"
cp "$RAIZ/scripts/agents/sync-rules" "$CON/scripts/agents/sync-rules"
mkdir -p "$CON/.barrilete/rules"
printf 'repo=o/reglas\nsha=%s\n' "$SHA1" >"$CON/.barrilete/rules.lock"
printf -- '---\nid: propia\nstatus: accepted\napplies_to: "*"\nscope: "*"\n---\nRegla propia del proyecto.\n' >"$CON/.barrilete/rules/propia.md"
CASA41="$TMP/casa-reglas"
nueva_casa "$CASA41"
tap_run out 0 "$INST" --home "$CASA41" --root "$CON" --project demo --rules-url "$TMP/reglas"
[ "$TAP_RC" = 0 ]; tap_check $? "441 reglas: instala con rules.lock y termina con 0" "status $TAP_RC: $out"
grep -qF 'Regla general v1. (`todos`)' "$CASA41/SOUL.md"; tap_check $? "441 reglas: SOUL.md trae las reglas generales del SHA del lock"
grep -qF 'Regla del encargado. (`enc-uno`)' "$CASA41/SOUL.md"; tap_check $? "441 reglas: SOUL.md trae las reglas del rol encargado"
grep -qF 'Regla propia del proyecto. (`propia`)' "$CASA41/SOUL.md"; tap_check $? "441 reglas: SOUL.md trae las reglas propias del proyecto"
grep -qF "o/reglas@$SHA1" "$CASA41/SOUL.md"; tap_check $? "441 reglas: el marcador dice el SHA del lock"
grep -qF 'Lo que escribió la persona.' "$CASA41/SOUL.md"; tap_check $? "441 reglas: SOUL.md conserva lo que había"
for id in coord-uno impl-uno propuesta vieja de-otro; do
  tap_run n 0 python3 "$TMP/cuenta.py" "(\`$id\`)" "$CASA41/SOUL.md"
  [ "$n" = 0 ]; tap_check $? "441 reglas: no entra una regla de otro rol, no accepted o de otro proyecto" "$id"
done
# El mismo filtro que sync-rules: SOUL.md contiene, tal cual, el bloque que imprime `sync-rules --role encargado`.
tap_run bloque 0 python3 "$CON/scripts/agents/sync-rules" --root "$CON" --url "$TMP/reglas" --role encargado
tap_run out 0 python3 -c 'import sys; print(sys.argv[1] in open(sys.argv[2], encoding="utf-8").read())' "$bloque" "$CASA41/SOUL.md"
[ "$out" = True ]; tap_check $? "441 reglas: SOUL.md lleva exactamente el bloque de sync-rules --role encargado" "$bloque"
# Idempotente.
cp "$CASA41/SOUL.md" "$TMP/soul-antes"
tap_run out 0 "$INST" --home "$CASA41" --root "$CON" --project demo --rules-url "$TMP/reglas"
cmp -s "$CASA41/SOUL.md" "$TMP/soul-antes"; tap_check $? "441 reglas: correrlo dos veces no cambia SOUL.md"
# Mover el lock actualiza el bloque.
printf 'repo=o/reglas\nsha=%s\n' "$SHA2" >"$CON/.barrilete/rules.lock"
tap_run out 0 "$INST" --home "$CASA41" --root "$CON" --project demo --rules-url "$TMP/reglas"
grep -qF 'Regla general v2.' "$CASA41/SOUL.md"; tap_check $? "441 reglas: con el lock en v2, SOUL.md trae la v2"
tap_run n 0 python3 "$TMP/cuenta.py" 'Regla general v1.' "$CASA41/SOUL.md"
[ "$n" = 0 ]; tap_check $? "441 reglas: con el lock en v2 no queda la v1"
tap_run n 0 python3 "$TMP/cuenta.py" "rules:begin" "$CASA41/SOUL.md"
[ "$n" = 1 ]; tap_check $? "441 reglas: queda un solo bloque de reglas" "veces: $n"
# Sin red de seguridad: un lock que no se puede leer no instala nada (cierra cerrado).
printf 'repo=o/reglas\nsha=%s\n' "0000000000000000000000000000000000000000" >"$CON/.barrilete/rules.lock"
cp "$CASA41/SOUL.md" "$TMP/soul-antes"
tap_run out 67 "$INST" --home "$CASA41" --root "$CON" --project demo --rules-url "$TMP/reglas"
[ "$TAP_RC" = 67 ]; tap_check $? "441 reglas: un lock que no se puede leer termina con 67" "status $TAP_RC: $out"
cmp -s "$CASA41/SOUL.md" "$TMP/soul-antes"; tap_check $? "441 reglas: un lock que no se puede leer no cambia SOUL.md"
# dry-run: lo dice y no escribe.
printf 'repo=o/reglas\nsha=%s\n' "$SHA1" >"$CON/.barrilete/rules.lock"
CASA42="$TMP/casa-reglas-dry"; nueva_casa "$CASA42"
tap_run out 0 "$INST" --home "$CASA42" --root "$CON" --project demo --rules-url "$TMP/reglas" --dry-run
grep -qF "rules block" <<<"$out"; tap_check $? "441 reglas: dry-run dice que escribiría el bloque de reglas" "$out"
grep -qF "(o/reglas@$SHA1)" <<<"$out"; tap_check $? "441 reglas: dry-run nombra la versión de las reglas (repo@sha del lock)" "$out"
tap_run n 0 python3 "$TMP/cuenta.py" 'rules:begin' "$CASA42/SOUL.md"
[ "$n" = 0 ]; tap_check $? "441 reglas: dry-run no escribe el bloque"
# Sin rules.lock (el REPO de arriba no tiene): instala sin bloque, avisa, y no deja uno viejo.
CASA43="$TMP/casa-sin-lock"; nueva_casa "$CASA43"
tap_run out 0 "$INST" --home "$CASA43" --root "$REPO" --project demo
[ "$TAP_RC" = 0 ]; tap_check $? "441 sin rules.lock: instala y termina con 0" "status $TAP_RC: $out"
grep -qF "rules.lock" <<<"$out"; tap_check $? "441 sin rules.lock: avisa que no hay reglas que copiar" "$out"
tap_run n 0 python3 "$TMP/cuenta.py" 'rules:begin' "$CASA43/SOUL.md"
[ "$n" = 0 ]; tap_check $? "441 sin rules.lock: SOUL.md no lleva bloque de reglas"

# 455: el spec de un worker le hace dejar su task id en el git dir del worktree, como el modelo
grep -qF '> "$(git rev-parse --absolute-git-dir)/barrilete-task-id"' "$RAIZ/.claude/skills/encargado/SKILL.md"
tap_check $? "455 skill encargado: el spec escribe barrilete-task-id"

tap_done
