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

# 443. El índice de la memoria compartida va a SOUL.md y la copia del repo a memory-repo/ (kit/ADR-012 D7, D8).
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/memory-fixture.sh"
crear_memoria "$TMP/memoria"

# 443. memory-index (kit/ADR-012 D4, D7, D8): el índice de los hechos del proyecto en el SHA de .barrilete/memory.lock.
MI="$RAIZ/scripts/agents/memory-index"
MEM="$TMP/memoria"
PROY="$TMP/proyecto"
candado "$PROY" "$MEM1"
DEST="$TMP/copia"
tap_run out 0 "$MI" --root "$PROY" --dest "$DEST" --url "$MEM" --shown-path "/casa/memory-repo"
[ "$TAP_RC" = 0 ]; tap_check $? "443 índice: termina con 0" "status $TAP_RC: $out"
grep -qxF -- '- `uno` (decision): Primera línea de uno.' <<<"$out"; tap_check $? "443 índice: una línea con id, tipo y primera línea del hecho" "$out"
grep -qxF -- '- `dos` (lesson): Primera línea de dos.' <<<"$out"; tap_check $? "443 índice: lista cada hecho del proyecto" "$out"
[[ $out != *'Segunda línea de uno.'* ]]; tap_check $? "443 índice: no copia la segunda línea" "$out"
[[ $out != *'ajeno'* ]]; tap_check $? "443 índice: no entra un hecho de la carpeta de otro proyecto" "$out"
[[ $out != *'tres'* ]]; tap_check $? "443 índice: no entra un hecho que no está en el SHA del lock" "$out"
grep -qF "<!-- memory:begin o/memoria@$MEM1 " <<<"$out"; tap_check $? "443 índice: el marcador dice repo y SHA del lock" "$out"
grep -qxF '<!-- memory:end -->' <<<"$out"; tap_check $? "443 índice: cierra el bloque" "$out"
grep -qF '/casa/memory-repo/barrilete/<id>.md' <<<"$out"; tap_check $? "443 índice: dice dónde leer el hecho entero" "$out"
[ -f "$DEST/barrilete/uno.md" ] && [ ! -e "$DEST/barrilete/tres.md" ]; tap_check $? "469 copia: es la del SHA del lock"
[ -f "$DEST/barrilete/uno.md" ]; tap_check $? "443 copia: trae el hecho entero"
cuantos_con "$MEM" "$DEST"
[ -f "$DEST/barrilete/uno.md" ] && [ "$n" = 0 ]; tap_check $? "469 copia: no guarda la URL de origen (podría llevar credenciales)" "veces: $n"
[ -f "$DEST/barrilete/uno.md" ] && [ ! -e "$DEST/poncho" ]; tap_check $? "469 copia: no trae la carpeta de otro proyecto"
cuantos_con 'Hecho de otro proyecto.' "$DEST"
[ -f "$DEST/barrilete/uno.md" ] && [ "$n" = 0 ]; tap_check $? "469 copia: el texto de otro proyecto no está ni en los archivos ni en objetos de git" "veces: $n"
cuantos_con 'ajeno' "$DEST"
[ -f "$DEST/barrilete/uno.md" ] && [ "$n" = 0 ]; tap_check $? "469 copia: el nombre del hecho de otro proyecto tampoco" "veces: $n"
[ -f "$DEST/barrilete/uno.md" ] && [ ! -e "$DEST/.git" ]; tap_check $? "469 copia: no trae la historia del repo de memoria"
tap_run n 0 find "$TMP" -maxdepth 1 -name '.memory-index-*'
[ -f "$DEST/barrilete/uno.md" ] && [ -z "$n" ]; tap_check $? "469 copia: no queda el clon entero al lado" "$n"
tap_run out 0 "$MI" --check "$DEST"
[ "$TAP_RC" = 0 ]; tap_check $? "469 copia: --check acepta la copia recién hecha" "status $TAP_RC: $out"

# 469. Un enlace dentro de la carpeta del proyecto no se copia: podría apuntar afuera de ella. Los dos apuntan a algo que
# existe y se reconoce (el hecho de otro proyecto), así seguirlos lo traería.
rama469 "$MEM" enlace469; ln -s ../poncho/ajeno.md "$MEM/barrilete/enlace"; ln -s ../poncho "$MEM/barrilete/enlace-carpeta"
mkdir "$MEM/barrilete/sub"; printf 'x\n' >"$MEM/barrilete/sub/nota"
grep -qF 'Hecho de otro proyecto.' "$MEM/barrilete/enlace" && grep -qF 'Hecho de otro proyecto.' "$MEM/barrilete/enlace-carpeta/ajeno.md"
tap_check $? "469 copia: los enlaces de la prueba llegan al hecho de otro proyecto"
sube469 "$MEM"; candado "$PROY" "$SHA469"
CE="$TMP/copia-enlace469"
tap_run out 0 "$MI" --root "$PROY" --dest "$CE" --url "$MEM"
[ "$TAP_RC" = 0 ] && [ -f "$CE/barrilete/uno.md" ]; tap_check $? "469 copia: con enlaces en la carpeta la copia se hace" "status $TAP_RC: $out"
[ -f "$CE/barrilete/uno.md" ] && [ ! -e "$CE/barrilete/enlace" ] && [ ! -L "$CE/barrilete/enlace" ]; tap_check $? "469 copia: no copia un enlace"
[ -f "$CE/barrilete/uno.md" ] && [ ! -e "$CE/barrilete/enlace-carpeta" ] && [ ! -L "$CE/barrilete/enlace-carpeta" ]; tap_check $? "469 copia: no copia un enlace a una carpeta"
cuantos_con 'Hecho de otro proyecto.' "$CE"
[ -f "$CE/barrilete/uno.md" ] && [ "$n" = 0 ]; tap_check $? "469 copia: lo que apunta un enlace no está en la copia" "veces: $n"
[ -f "$CE/barrilete/sub/nota" ]; tap_check $? "469 copia: trae las subcarpetas del proyecto"

# 469. Un --dest que ya existe se rechaza y no se toca. También el que solo existe una vez normalizado (`nada/..` es la
# carpeta actual).
YA="$TMP/ya"; mkdir -p "$YA/carpeta" "$YA/actual"; printf 'mío\n' >"$YA/carpeta/nota"; printf 'mío\n' >"$YA/archivo"
printf 'mío\n' >"$YA/actual/nota"; ln -s "$YA/no-hay" "$YA/colgado"
for dest in "$YA/carpeta" "$YA/archivo" "$YA/colgado"; do
  tap_run out 64 "$MI" --root "$PROY" --dest "$dest" --url "$MEM"
  [ "$TAP_RC" = 64 ] && [[ $out == *"--dest already exists"*"$dest"* ]]; tap_check $? "469 dest que existe: lo dice y nombra la ruta" "$dest: status $TAP_RC: $out"
done
tap_run n 0 find "$YA" -mindepth 1
[ "$(cat "$YA/carpeta/nota" "$YA/archivo" "$YA/actual/nota")" = "$(printf 'mío\nmío\nmío')" ] && [ -L "$YA/colgado" ] && [ ! -e "$YA/no-hay" ] && [ "$(wc -l <<<"$n" | tr -d ' ')" = 6 ]
tap_check $? "469 dest que existe: no se toca" "$n"
pushd "$YA/actual" >/dev/null || exit 1
tap_run out 64 "$MI" --root "$PROY" --dest "nada/.." --url "$MEM"
popd >/dev/null || exit 1
[ "$TAP_RC" = 64 ] && [[ $out == *"--dest already exists"* ]]; tap_check $? "469 dest nada/..: es la carpeta actual y se rechaza" "status $TAP_RC: ${out:0:200}"
tap_run n 0 find "$YA/actual" -mindepth 1
[ "$n" = "$YA/actual/nota" ]; tap_check $? "469 dest nada/..: no escribe en la carpeta actual" "$n"
tap_run out 64 "$MI" --root "$PROY" --dest "$YA/archivo/" --url "$MEM"
[ "$TAP_RC" = 64 ] && [[ $out == *"--dest already exists"*"$YA/archivo"* ]]; tap_check $? "469 dest que existe con barra final: se rechaza" "status $TAP_RC: ${out:0:300}"

# 469. Un --dest que aparece mientras se clona tampoco se mezcla ni se firma. Un git falso en PATH lo crea justo después del
# checkout, el último paso del clon: con un archivo ajeno y un hecho editado, o vacío.
candado "$PROY" "$MEM1"
FALSO="$TMP/git-falso"; mkdir -p "$FALSO"
cat >"$FALSO/git" <<'SH'
#!/usr/bin/env bash
"$GIT_REAL" "$@" || exit
case " $* " in *" checkout "*) : ;; *) exit 0 ;; esac
case $CARRERA in
  lleno) mkdir -p "$CARRERA_DEST/barrilete"; printf 'ajeno\n' >"$CARRERA_DEST/barrilete/ajeno-local.md"
         printf 'editado\n' >"$CARRERA_DEST/barrilete/uno.md" ;;
  vacio) mkdir "$CARRERA_DEST" ;;
esac
SH
chmod +x "$FALSO/git"
tap_run GIT_REAL 0 command -v git
carrera469() { tap_run out 3 env PATH="$FALSO:$PATH" GIT_REAL="$GIT_REAL" CARRERA="$1" CARRERA_DEST="$TMP/carrera-$1/copia" \
  "$MI" --root "$PROY" --dest "$TMP/carrera-$1/copia" --url "$MEM"; }
carrera469 vacio
CA="$TMP/carrera-vacio/copia"
RC469=$TAP_RC
tap_run n 0 find "$CA" -mindepth 1
[ "$RC469" = 3 ] && [ -d "$CA" ] && [ -z "$n" ]; tap_check $? "469 dest vacío creado al clonar: no escribe adentro" "$n"
carrera469 lleno
CA="$TMP/carrera-lleno/copia"
[ -f "$CA/barrilete/ajeno-local.md" ]; tap_check $? "469 dest creado al clonar: el git falso lo creó" "status $TAP_RC: ${out:0:300}"
[ "$TAP_RC" = 3 ] && [[ $out == *"--dest already exists and is not touched: $CA"* ]]; tap_check $? "469 dest creado al clonar: termina con 3 y lo dice" "status $TAP_RC: ${out:0:300}"
[[ $out != *'memory:begin'* ]]; tap_check $? "469 dest creado al clonar: no imprime bloque"
[ "$(cat "$CA/barrilete/uno.md")" = editado ]; tap_check $? "469 dest creado al clonar: no pisa el hecho editado"
[ -f "$CA/barrilete/ajeno-local.md" ] && [ ! -e "$CA/.barrilete-manifest" ]; tap_check $? "469 dest creado al clonar: no firma la mezcla"
tap_run n 0 find "$TMP/carrera-lleno" "$TMP/carrera-vacio" -maxdepth 1 -name '.memory-index-*'
[ -d "$TMP/carrera-vacio/copia" ] && [ -z "$n" ]; tap_check $? "469 dest creado al clonar: no queda el clon al lado" "$n"

# 469. El manifiesto firma solo lo clonado: lo que se escribe en --dest entre el mkdir que lo reclama y el traslado de la
# copia no queda firmado y --check la rechaza. El falso es un sitecustomize en PYTHONPATH que escribe justo después del mkdir.
mkdir -p "$TMP/falla-firma"
cat >"$TMP/falla-firma/sitecustomize.py" <<'PY'
import os
_mkdir = os.mkdir
def mkdir(path, *a, **k):
    _mkdir(path, *a, **k)
    if str(path) == os.environ["FIRMA_DEST"]:
        with open(os.path.join(str(path), "colado"), "w") as fh:
            fh.write("colado\n")
os.mkdir = mkdir
PY
CF="$TMP/copia-firma"
tap_run out 0 env PYTHONPATH="$TMP/falla-firma" FIRMA_DEST="$CF" "$MI" --root "$PROY" --dest "$CF" --url "$MEM"
[ "$TAP_RC" = 0 ] && [ -f "$CF/barrilete/uno.md" ] && [ -f "$CF/colado" ]; tap_check $? "469 firma: la copia se hace con un archivo escrito después del mkdir" "status $TAP_RC: ${out:0:300}"
tap_run out 3 "$MI" --check "$CF"
[ "$TAP_RC" = 3 ] && [[ $out == *"has local changes or commits"* ]]; tap_check $? "469 firma: --check rechaza lo que no vino del clon" "status $TAP_RC: $out"

# 469. El tamaño del índice: 300 caracteres por línea y 16384 bytes el bloque; pasado eso falla y no recorta.
limite469() { rm -rf "$TMP/copia-limite"; tap_run out "$1" "$MI" --root "$PROY" --dest "$TMP/copia-limite" --url "$MEM" --shown-path "/casa/memory-repo"; }
rama469 "$MEM" linea300; hecho_de_linea "$MEM" largo 300; sube469 "$MEM"; candado "$PROY" "$SHA469"
limite469 0
[ "$TAP_RC" = 0 ]; tap_check $? "469 línea de 300 caracteres: pasa" "status $TAP_RC: $out"
grep -q -- '^- `largo` (lesson): é' <<<"$out"; tap_check $? "469 línea de 300 caracteres: entra entera"
rama469 "$MEM" linea301; hecho_de_linea "$MEM" largo 301; sube469 "$MEM"; candado "$PROY" "$SHA469"
limite469 3
[ "$TAP_RC" = 3 ]; tap_check $? "469 línea de 301 caracteres: termina con 3" "status $TAP_RC: $out"
[ "$TAP_RC" = 3 ] && [[ $out != *'memory:begin'* ]]; tap_check $? "469 línea de 301 caracteres: no imprime bloque"
[[ $out == *'barrilete/largo.md'* ]]; tap_check $? "469 línea de 301 caracteres: dice qué hecho es" "$out"
[ "$TAP_RC" = 3 ] && [ ! -e "$TMP/copia-limite" ]; tap_check $? "469 línea de 301 caracteres: no deja copia"
candado "$PROY" "$MEM1"
limite469 0
tap_run base 0 python3 -c 'import sys; print(len(sys.argv[1].encode()) + 1)' "$out"
rama469 "$MEM" bloque-justo; rellenar "$MEM" $((16384 - base)); sube469 "$MEM"; candado "$PROY" "$SHA469"
limite469 0
[ "$TAP_RC" = 0 ]; tap_check $? "469 bloque de 16384 bytes: pasa" "status $TAP_RC"
tap_run bytes 0 python3 -c 'import sys; print(len(sys.argv[1].encode()) + 1)' "$out"
[ "$bytes" = 16384 ]; tap_check $? "469 bloque de 16384 bytes: es del tamaño justo" "$bytes"
rama469 "$MEM" bloque-pasado; rellenar "$MEM" $((16385 - base)); sube469 "$MEM"; candado "$PROY" "$SHA469"
limite469 3
[ "$TAP_RC" = 3 ]; tap_check $? "469 bloque de 16385 bytes: termina con 3" "status $TAP_RC"
[ "$TAP_RC" = 3 ] && [[ $out != *'memory:begin'* ]]; tap_check $? "469 bloque de 16385 bytes: no imprime bloque"
[[ $out == *'16385 bytes'* ]]; tap_check $? "469 bloque de 16385 bytes: dice el total" "${out:0:300}"
[ "$TAP_RC" = 3 ] && [ ! -e "$TMP/copia-limite" ]; tap_check $? "469 bloque de 16385 bytes: no deja copia"
candado "$PROY" "$MEM1"

# 469. agents_map.py marca memory-index como infra.
MAPA="$TMP/mapa469"; mkdir -p "$MAPA/docs" "$MAPA/scripts/agents"
cp "$RAIZ/docs/agents-map.json" "$MAPA/docs/agents-map.json"; cp "$RAIZ/scripts/agents/agents_map.py" "$MAPA/scripts/agents/agents_map.py"
tap_run out 0 git -C "$MAPA" init -q -b main
tap_run out 0 git -C "$MAPA" add -A
tap_run out 0 git -C "$MAPA" commit -qm base
printf '# cambio\n' >"$MAPA/scripts/agents/memory-index"
pushd "$MAPA" >/dev/null || exit 1
tap_run out 0 python3 scripts/agents/agents_map.py --base main --json
popd >/dev/null || exit 1
tap_run infra 0 python3 -c 'import json, sys; print(" ".join(f for s in json.loads(sys.argv[1])["sensitive"] if s["type"] == "infra" for f in s["files"]))' "$out"
[[ $infra == *'scripts/agents/memory-index'* ]]; tap_check $? "469 agents_map: un cambio en memory-index es infra" "$infra"

# Todo lo que no se puede leer falla con 3 y no imprime un bloque.
# indice_de <caso>: deja en $out la salida y en $TAP_RC el estado de correr memory-index sobre $PROY.
indice_de() { rm -rf "$TMP/copia-$1"; tap_run out 3 "$MI" --root "$PROY" --dest "$TMP/copia-$1" --url "$MEM"; }
rm "$PROY/.barrilete/memory.lock"
indice_de sin-lock
[ "$TAP_RC" = 3 ]; tap_check $? "443 sin memory.lock: termina con 3" "status $TAP_RC: $out"
for caso in "repo=sin-barra|sha=$MEM1|project=barrilete" "repo=o/memoria|sha=abc123|project=barrilete" \
  "repo=o/memoria|sha=$MEM1" "repo=o/memoria|sha=$MEM1|project=../poncho" "repo=o/memoria|sha=$MEM1|project=barrilete|otra=x" \
  "repo=o/memoria|sha=0000000000000000000000000000000000000000|project=barrilete" "repo=o/memoria|sha=$MEM1|project=no-existe"; do
  tr '|' '\n' <<<"$caso" >"$PROY/.barrilete/memory.lock"
  indice_de lock
  [ "$TAP_RC" = 3 ]; tap_check $? "443 un memory.lock que no se puede leer: termina con 3" "$caso"
  [[ $out != *'memory:begin'* ]]; tap_check $? "443 un memory.lock que no se puede leer: no imprime bloque" "$caso"
done

# Un hecho malo en el SHA del lock: falla, no lo copia a la casa del bot.
# malo <nombre> <cómo romper el repo>: un commit sobre MEM1 en una rama aparte, y el lock en ese commit.
malo() {
  tap_run out 0 git -C "$MEM" checkout -q -B "malo-$1" "$MEM1"
  "malo_$1"
  tap_run out 0 git -C "$MEM" add -A
  tap_run out 0 git -C "$MEM" commit -qm "$1"
  tap_run SHAM 0 git -C "$MEM" rev-parse HEAD
  tap_run out 0 git -C "$MEM" checkout -q main
  candado "$PROY" "$SHAM"
  indice_de "$1"
}
printf -- '---\nid: secreto\ntype: lesson\ndate: 2026-12-01\nsource: x\n---\nDato de fuera del repo.\n' >"$TMP/afuera.md"
malo_enlace() { ln -s "$TMP/afuera.md" "$MEM/barrilete/secreto.md"; }
malo_carpeta() { rm -rf "$MEM/barrilete"; ln -s poncho "$MEM/barrilete"; }
malo_tipo() { hecho "$MEM" barrilete mal opinion "Texto."; }
malo_id() { hecho "$MEM" barrilete mal lesson "Texto."; mv "$MEM/barrilete/mal.md" "$MEM/barrilete/otro.md"; }
malo_marca() { hecho "$MEM" barrilete mal lesson "Antes <!-- encargado:end --> después."; }
malo_vacio() { printf -- '---\nid: mal\ntype: lesson\ndate: 2026-12-01\nsource: x\n---\n' >"$MEM/barrilete/mal.md"; }
malo_control() { hecho "$MEM" barrilete mal lesson $'con \e[31m color'; }
malo_abierto() { printf -- '---\nid: mal\ntype: lesson\nTexto.\n' >"$MEM/barrilete/mal.md"; }
for m in enlace carpeta tipo id marca vacio control abierto; do
  malo "$m"
  [ "$TAP_RC" = 3 ]; tap_check $? "443 un hecho malo en el SHA: termina con 3" "$m: status $TAP_RC: $out"
  [[ $out != *'memory:begin'* ]]; tap_check $? "443 un hecho malo en el SHA: no imprime bloque" "$m"
done

# Una carpeta sin hechos todavía: un bloque que lo dice.
tap_run out 0 git -C "$MEM" checkout -q -B vacia "$MEM1"
rm "$MEM/barrilete/uno.md" "$MEM/barrilete/dos.md"
tap_run out 0 git -C "$MEM" commit -qam vacia
tap_run SHAV 0 git -C "$MEM" rev-parse HEAD
tap_run out 0 git -C "$MEM" checkout -q main
candado "$PROY" "$SHAV"
tap_run out 0 "$MI" --root "$PROY" --dest "$TMP/copia-vacia" --url "$MEM"
grep -qF 'No facts yet.' <<<"$out"; tap_check $? "443 carpeta sin hechos: el bloque lo dice" "$out"

# Un error de git no imprime credenciales de la URL.
candado "$PROY" "$MEM1"
tap_run out 3 "$MI" --root "$PROY" --dest "$TMP/copia-url" --url "file://usuario:clave-secreta@localhost/no-existe.git"
[ "$TAP_RC" = 3 ]; tap_check $? "443 un clon que falla: termina con 3" "status $TAP_RC: $out"
grep -qF 'could not clone' <<<"$out"; tap_check $? "443 un clon que falla: lo dice" "$out"
[[ $out != *'clave-secreta'* ]]; tap_check $? "443 un clon que falla: no imprime la credencial" "$out"

# El kit (la plantilla) tiene su memory.lock. Un proyecto pone el suyo cuando quiere: ahí este caso no aplica.
tap_run plantilla 0 python3 -c 'import json, os, sys; p = sys.argv[1]; print(os.path.isfile(p) and json.load(open(p)).get("template") is True)' "$RAIZ/.agent-kit.json"
if [ "$plantilla" = True ]; then
  lock=""
  [ -f "$RAIZ/.barrilete/memory.lock" ] && lock=$(cat "$RAIZ/.barrilete/memory.lock")
  # El memory.lock es del kit (su repo de memoria, privado): el init, que usan install.py, update.py y grow.py, no lo deja.
  NUEVO="$TMP/proyecto-nuevo"; mkdir -p "$NUEVO"
  (cd "$RAIZ" && git ls-files -z -co --exclude-standard | tar --null -T - -cf -) | (cd "$NUEVO" && tar -xf -)
  mkdir -p "$NUEVO/.barrilete"; printf 'repo=o/memoria\n' >"$NUEVO/.barrilete/memory.lock"
  tap_run out 0 git -C "$NUEVO" init -q -b main
  for modo in completo chico; do
    rm -rf "$TMP/nuevo-$modo"; cp -R "$NUEVO" "$TMP/nuevo-$modo"
    extra=(); [ "$modo" = chico ] && extra=(--small)
    # init-template.sh trabaja sobre el repo del directorio actual: hay que entrar a la copia, o reescribe este checkout.
    pushd "$TMP/nuevo-$modo" >/dev/null || exit 1
    [ "$(pwd -P)" = "$TMP/nuevo-$modo" ] && tap_run out 0 env AGENT_KIT_NO_RULES_SYNC=1 ./scripts/init-template.sh Demo main ${extra[@]+"${extra[@]}"} --no-flow-line
    popd >/dev/null || exit 1
    [ ! -e "$TMP/nuevo-$modo/.barrilete/memory.lock" ]; tap_check $? "443 el init no deja el memory.lock del kit" "$modo"
    if [ "$modo" = completo ]; then
      # Las rutas literales y sin `?` de la sección verify tienen que existir en el proyecto (check-docs falla si no).
      tap_run faltan 0 python3 -c 'import json, os, sys; os.chdir(sys.argv[1]); m = json.load(open("docs/agents-map.json")); print(" ".join(p for v in m["verify"] for p in v.get("when", []) if p[0] != "?" and "*" not in p and not os.path.exists(p)))' "$TMP/nuevo-$modo"
      [ -z "$faltan" ]; tap_check $? "443 el mapa de un proyecto nuevo no pide archivos que el init borra" "$faltan"
    fi
    [ "$modo" != chico ] || [ ! -e "$TMP/nuevo-$modo/scripts/agents/memory-index" ]; tap_check $? "443 el init --small borra memory-index con los instaladores" "$modo"
  done
  grep -qxF 'repo=lautioliver/barrilete-memory' <<<"$lock"; tap_check $? "443 el kit fija el repo de memoria"
  grep -qxE 'sha=[0-9a-f]{40}' <<<"$lock"; tap_check $? "443 el kit fija un SHA entero"
  grep -qxF 'project=barrilete' <<<"$lock"; tap_check $? "443 el kit nombra su carpeta"
else
  tap_skip "443 el kit fija el repo de memoria" "no es la plantilla"
  tap_skip "443 el kit fija un SHA entero" "no es la plantilla"
  tap_skip "443 el kit nombra su carpeta" "no es la plantilla"
  tap_skip "443 el init no deja el memory.lock del kit" "no es la plantilla"
  tap_skip "443 el init --small borra memory-index con los instaladores" "no es la plantilla"
fi
cp "$RAIZ/scripts/agents/memory-index" "$CON/scripts/agents/memory-index"
printf 'repo=o/reglas\nsha=%s\n' "$SHA1" >"$CON/.barrilete/rules.lock"
candado "$CON" "$MEM1"
CASA51="$TMP/casa-memoria"; nueva_casa "$CASA51"
inst443() { tap_run out "$1" "$INST" --home "$2" --root "$CON" --project demo --rules-url "$TMP/reglas" --memory-url "$TMP/memoria" "${@:3}"; }
inst443 0 "$CASA51"
[ "$TAP_RC" = 0 ]; tap_check $? "443 encargado: instala con memory.lock y termina con 0" "status $TAP_RC: $out"
grep -qxF -- '- `uno` (decision): Primera línea de uno.' "$CASA51/SOUL.md"; tap_check $? "443 encargado: SOUL.md trae el índice"
[[ $(cat "$CASA51/SOUL.md") != *ajeno* ]]; tap_check $? "443 encargado: SOUL.md no trae hechos de otro proyecto"
grep -qF "$CASA51/memory-repo/barrilete/<id>.md" "$CASA51/SOUL.md"; tap_check $? "443 encargado: SOUL.md dice dónde está la copia"
[ -f "$CASA51/memory-repo/barrilete/uno.md" ] && [ ! -e "$CASA51/memory-repo/barrilete/tres.md" ]; tap_check $? "469 encargado: deja la copia del SHA del lock, dentro de la casa"
grep -qF 'Regla del encargado.' "$CASA51/SOUL.md"; tap_check $? "443 encargado: las reglas siguen en la sección"
cp "$CASA51/SOUL.md" "$TMP/soul-antes"
inst443 0 "$CASA51"
cmp -s "$CASA51/SOUL.md" "$TMP/soul-antes"; tap_check $? "443 encargado: correrlo dos veces no cambia SOUL.md"
tap_run n 0 find "$CASA51" -name '.encargado-*'
[ -z "$n" ]; tap_check $? "443 encargado: no deja temporales" "$n"
candado "$CON" "$MEM2"
inst443 0 "$CASA51"
grep -qF -- '- `tres` (convention): Primera línea de tres.' "$CASA51/SOUL.md"; tap_check $? "443 encargado: mover el lock actualiza el índice"
[ -f "$CASA51/memory-repo/barrilete/tres.md" ]; tap_check $? "469 encargado: mover el lock actualiza la copia"
tap_run n 0 python3 "$TMP/cuenta.py" 'memory:begin' "$CASA51/SOUL.md"
[ "$n" = 1 ]; tap_check $? "443 encargado: queda un solo índice" "veces: $n"
candado "$CON" 0000000000000000000000000000000000000000
cp "$CASA51/SOUL.md" "$TMP/soul-antes"
inst443 67 "$CASA51"
[ "$TAP_RC" = 67 ]; tap_check $? "443 encargado: un memory.lock que no se puede leer termina con 67" "status $TAP_RC: $out"
cmp -s "$CASA51/SOUL.md" "$TMP/soul-antes"; tap_check $? "443 encargado: un memory.lock que no se puede leer no cambia SOUL.md"
[ -f "$CASA51/memory-repo/barrilete/tres.md" ]; tap_check $? "469 encargado: un memory.lock que no se puede leer no cambia la copia"
candado "$CON" "$MEM1"
CASA52="$TMP/casa-memoria-dry"; nueva_casa "$CASA52"
inst443 0 "$CASA52" --dry-run
grep -qF "(o/memoria@$MEM1)" <<<"$out"; tap_check $? "443 encargado: dry-run nombra la versión de la memoria" "$out"
[ ! -e "$CASA52/memory-repo" ]; tap_check $? "443 encargado: dry-run no copia el repo"
CASA53="$TMP/casa-memoria-ajena"; nueva_casa "$CASA53"; mkdir "$CASA53/memory-repo"; printf 'mío\n' >"$CASA53/memory-repo/nota"
inst443 65 "$CASA53"
[ "$TAP_RC" = 65 ]; tap_check $? "443 encargado: una carpeta memory-repo que no es una copia no se pisa" "status $TAP_RC: $out"
[ -f "$CASA53/memory-repo/nota" ]; tap_check $? "443 encargado: la carpeta ajena sigue ahí"
# Trabajo local en memory-repo/: el instalador no lo borra (65) y no escribe nada.
ajeno443() { # ajeno443 <casa> <cómo ensuciar la copia>
  nueva_casa "$1"
  inst443 0 "$1"
  "$2" "$1/memory-repo"
  inst443 65 "$1"
}
toca_editado() { printf 'mío\n' >>"$1/barrilete/uno.md"; }
toca_nuevo() { printf 'mío\n' >"$1/barrilete/nota.md"; }
toca_borrado() { rm "$1/barrilete/dos.md"; }
toca_git() { tap_run out 0 git -C "$1" init -q; }
for toque in editado nuevo borrado git; do
  ajeno443 "$TMP/casa-local-$toque" "toca_$toque"
  [ "$TAP_RC" = 65 ]; tap_check $? "469 encargado: una copia nueva con trabajo local no se reemplaza" "$toque: status $TAP_RC: $out"
done
[ -f "$TMP/casa-local-nuevo/memory-repo/barrilete/nota.md" ]; tap_check $? "443 encargado: el archivo local sigue ahí"
# 469. El instalador no escribe nada si el índice pasa el límite, y reemplaza la copia de antes por la de solo el proyecto.
cp "$RAIZ/scripts/agents/memory-index" "$CON/scripts/agents/memory-index"
rama469 "$TMP/memoria" encargado-linea; hecho_de_linea "$TMP/memoria" largo 301; sube469 "$TMP/memoria"; LINEA469=$SHA469
rama469 "$TMP/memoria" encargado-bloque; rellenar "$TMP/memoria" 17000; sube469 "$TMP/memoria"; BLOQUE469=$SHA469
for limite in "$LINEA469" "$BLOQUE469"; do
  L469="$TMP/casa-limite-$limite"; nueva_casa "$L469"; cp "$L469/SOUL.md" "$TMP/soul-limite"
  candado "$CON" "$limite"
  inst443 67 "$L469"
  [ "$TAP_RC" = 67 ]; tap_check $? "469 encargado: un índice pasado de tamaño termina con 67" "status $TAP_RC"
  [ "$TAP_RC" = 67 ] && cmp -s "$L469/SOUL.md" "$TMP/soul-limite"; tap_check $? "469 encargado: un índice pasado de tamaño no toca SOUL.md"
  [ "$TAP_RC" = 67 ] && [ ! -e "$L469/memory-repo" ] && [ ! -e "$L469/skills/rotate-room-chat" ]; tap_check $? "469 encargado: un índice pasado de tamaño no escribe nada más"
done
candado "$CON" "$MEM1"
V469="$TMP/casa-vieja"; nueva_casa "$V469"
copia_vieja "$V469/memory-repo" "$TMP/memoria" "$MEM1"
inst443 0 "$V469"
[ "$TAP_RC" = 0 ]; tap_check $? "469 encargado: una copia de antes sin trabajo local se reemplaza" "status $TAP_RC: $out"
[ -f "$V469/memory-repo/barrilete/uno.md" ] && [ ! -e "$V469/memory-repo/poncho" ] && [ ! -e "$V469/memory-repo/.git" ]; tap_check $? "469 encargado: queda solo la carpeta del proyecto"
cuantos_con 'Hecho de otro proyecto.' "$V469/memory-repo"
[ -f "$V469/memory-repo/barrilete/uno.md" ] && [ "$n" = 0 ]; tap_check $? "469 encargado: la copia nueva no guarda hechos de otro proyecto" "veces: $n"
for toque in editado nuevo commit rama; do
  V469="$TMP/casa-vieja-$toque"; nueva_casa "$V469"
  copia_vieja "$V469/memory-repo" "$TMP/memoria" "$MEM1"
  ensucia_vieja "$V469/memory-repo" "$toque"
  inst443 65 "$V469"
  [ "$TAP_RC" = 65 ] && queda_vieja "$V469/memory-repo" "$toque"; tap_check $? "469 encargado: una copia de antes con trabajo local no se reemplaza" "$toque: status $TAP_RC: $out"
done
candado "$CON" "$MEM2"
# Un corte durante el clon no deja la copia temporal.
cp "$CON/scripts/agents/memory-index" "$TMP/memory-index-bueno"
printf '#!/usr/bin/env python3\nimport os, signal, sys\nif "--dest" in sys.argv:\n    os.makedirs(sys.argv[sys.argv.index("--dest") + 1])\n    os.kill(os.getppid(), signal.SIGTERM)\n' >"$CON/scripts/agents/memory-index"
CASA55="$TMP/casa-corte"; nueva_casa "$CASA55"; mkdir -p "$TMP/tmp-corte"
tap_run out 143 env TMPDIR="$TMP/tmp-corte" "$INST" --home "$CASA55" --root "$CON" --project demo --rules-url "$TMP/reglas"
tap_run n 0 find "$TMP/tmp-corte" -name 'bot-memory-*'
[ -z "$n" ]; tap_check $? "443 encargado: un corte durante el clon no deja la copia temporal" "status $TAP_RC: $n"
cp "$TMP/memory-index-bueno" "$CON/scripts/agents/memory-index"
rm "$CON/scripts/agents/memory-index"
inst443 66 "$CASA52"
[ "$TAP_RC" = 66 ]; tap_check $? "443 encargado: memory.lock sin memory-index termina con 66" "status $TAP_RC: $out"
rm "$CON/.barrilete/memory.lock"
inst443 0 "$CASA51"
grep -qF 'memory.lock' <<<"$out"; tap_check $? "443 encargado sin memory.lock: avisa" "$out"
tap_run n 0 python3 "$TMP/cuenta.py" 'memory:begin' "$CASA51/SOUL.md"
[ "$n" = 0 ]; tap_check $? "443 encargado sin memory.lock: la sección va sin índice"

# 455: el spec de un worker le hace dejar su task id en el git dir del worktree, como el modelo
grep -qF '> "$(git rev-parse --absolute-git-dir)/barrilete-task-id"' "$RAIZ/.claude/skills/encargado/SKILL.md"
tap_check $? "455 skill encargado: el spec escribe barrilete-task-id"

# 443. --help prints the whole header: every comment line from line 2 up to the first line of code, and nothing else.
header=$(awk 'NR==1{next} !/^#/{exit} {sub(/^# ?/, ""); print}' "$INST")
tap_run out 0 "$INST" --help
[ "$out" = "$header" ]; tap_check $? "443 encargado: --help prints the whole header" "last line: ${out##*$'\n'}"

tap_done
