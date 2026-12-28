#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2319,SC2016  # out lo asigna tap_run; el $? de una aserción es el de la aserción; los backticks de las reglas son texto
# Tests de scripts/agents/install-role-bot.sh (#430, ADR-011): el instalador de los bots de rol implementer y reviewer.
# Deja en su casa la skill rotate-room-chat y una sección de SOUL.md con el bloque de reglas del rol (sync-rules --role).
# Todo pasa en carpetas temporales: una casa de bot falsa y un checkout falso del kit; nada toca ~/.orca.
# Uso: bash scripts/agents/test-install-role-bot.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-install-role-bot-XXXXXX")
TMP=$(cd "$TMP" && pwd -P)
# shellcheck disable=SC2016  # se expande al salir, no ahora
tap_at_exit 'chmod -R u+w "$TMP"; rm -rf "$TMP"'

# El checkout del kit desde el que se corre el instalador: un repo git con el script y la skill. La ruta lleva espacio y apóstrofo.
KIT="$TMP/kit o'neil"
mkdir -p "$KIT/.claude/skills" "$KIT/scripts/agents"
cp -R "$RAIZ/.claude/skills/rotate-room-chat" "$KIT/.claude/skills/rotate-room-chat"
cp "$RAIZ/scripts/agents/install-role-bot.sh" "$KIT/scripts/agents/install-role-bot.sh"
git -C "$KIT" init -q
INST="$KIT/scripts/agents/install-role-bot.sh"

nueva_casa() { # nueva_casa <dir>: una casa de bot como la que crea Orca
  mkdir -p "$1/skills" "$1/memory" "$1/.claude" "$1/.agents"
  ln -s "$1/skills" "$1/.claude/skills"
  printf '{"id":"x","name":"Implementer Poncho","agent":"claude"}\n' >"$1/bot.json"
  printf '# Implementer Poncho\n\nLo que escribió la persona.\n' >"$1/SOUL.md"
}
cat >"$TMP/cuenta.py" <<'PY'
import sys
print(sum(sys.argv[1] in l for l in open(sys.argv[2], encoding="utf-8")))
PY

# --- Instala en una casa nueva, para cada rol: la skill y la sección de SOUL.md. Nada de hook ni otras skills.
CASA="$TMP/casa-implementer"
nueva_casa "$CASA"
tap_run out 0 "$INST" --role "implementer" --home "$CASA" --project poncho
[ "$TAP_RC" = 0 ]; tap_check $? "implementer instala: termina con 0" "status $TAP_RC: $out"
[ -f "$CASA/skills/rotate-room-chat/SKILL.md" ] && cmp -s "$KIT/.claude/skills/rotate-room-chat/SKILL.md" "$CASA/skills/rotate-room-chat/SKILL.md"; tap_check $? "implementer instala: copia rotate-room-chat a skills/"
[ -f "$CASA/.claude/skills/rotate-room-chat/pending.py" ] && [ -f "$CASA/skills/rotate-room-chat/context.py" ]; tap_check $? "implementer instala: lleva pending.py y context.py y se ve por .claude/skills"
grep -qF "Lo que escribió la persona." "$CASA/SOUL.md"; tap_check $? "implementer instala: SOUL.md conserva lo que había"
grep -qF "<!-- implementer:begin -->" "$CASA/SOUL.md" && grep -qF "<!-- implementer:end -->" "$CASA/SOUL.md"; tap_check $? "implementer instala: SOUL.md tiene la sección del rol con sus marcas"
grep -qF "poncho" "$CASA/SOUL.md"; tap_check $? "implementer instala: SOUL.md nombra el proyecto"
[ ! -e "$CASA/.claude/settings.json" ]; tap_check $? "implementer instala: no escribe hook de guardrails"
[ "$(ls "$CASA/skills")" = "rotate-room-chat" ]; tap_check $? "implementer instala: no copia otras skills"
[ -z "$(find "$CASA" -name '.role-bot-*')" ]; tap_check $? "implementer instala: no deja temporales"
CASA="$TMP/casa-reviewer"
nueva_casa "$CASA"
tap_run out 0 "$INST" --role "reviewer" --home "$CASA" --project poncho
[ "$TAP_RC" = 0 ]; tap_check $? "reviewer instala: termina con 0" "status $TAP_RC: $out"
[ -f "$CASA/skills/rotate-room-chat/SKILL.md" ] && cmp -s "$KIT/.claude/skills/rotate-room-chat/SKILL.md" "$CASA/skills/rotate-room-chat/SKILL.md"; tap_check $? "reviewer instala: copia rotate-room-chat a skills/"
[ -f "$CASA/.claude/skills/rotate-room-chat/pending.py" ] && [ -f "$CASA/skills/rotate-room-chat/context.py" ]; tap_check $? "reviewer instala: lleva pending.py y context.py y se ve por .claude/skills"
grep -qF "Lo que escribió la persona." "$CASA/SOUL.md"; tap_check $? "reviewer instala: SOUL.md conserva lo que había"
grep -qF "<!-- reviewer:begin -->" "$CASA/SOUL.md" && grep -qF "<!-- reviewer:end -->" "$CASA/SOUL.md"; tap_check $? "reviewer instala: SOUL.md tiene la sección del rol con sus marcas"
grep -qF "poncho" "$CASA/SOUL.md"; tap_check $? "reviewer instala: SOUL.md nombra el proyecto"
[ ! -e "$CASA/.claude/settings.json" ]; tap_check $? "reviewer instala: no escribe hook de guardrails"
[ "$(ls "$CASA/skills")" = "rotate-room-chat" ]; tap_check $? "reviewer instala: no copia otras skills"
[ -z "$(find "$CASA" -name '.role-bot-*')" ]; tap_check $? "reviewer instala: no deja temporales"

# --- Lo que no es válido se rechaza con 64 y no escribe nada.
sin_nada() { [ ! -e "$1/skills/rotate-room-chat" ] && cmp -s "$1/SOUL.md" "$TMP/soul-orig"; }
printf '# Implementer Poncho\n\nLo que escribió la persona.\n' >"$TMP/soul-orig"
C1="$TMP/casa-invalida"; nueva_casa "$C1"
tap_run out 64 "$INST" --home "$C1" --project poncho
[ "$TAP_RC" = 64 ]; tap_check $? "sin --role: termina con 64" "status $TAP_RC: $out"
tap_run out 64 "$INST" --role encargado --home "$C1" --project poncho
[ "$TAP_RC" = 64 ]; tap_check $? "un rol que no es implementer ni reviewer: termina con 64" "status $TAP_RC: $out"
tap_run out 64 "$INST" --role implementer --project poncho
[ "$TAP_RC" = 64 ]; tap_check $? "sin --home: termina con 64" "status $TAP_RC: $out"
mkdir "$TMP/no-casa"
tap_run out 64 "$INST" --role implementer --home "$TMP/no-casa" --project poncho
[ "$TAP_RC" = 64 ] && [ ! -e "$TMP/no-casa/skills" ]; tap_check $? "sin bot.json: termina con 64 y no escribe" "status $TAP_RC: $out"
tap_run out 64 "$INST" --role implementer --home "$C1" --project $'dos\nlíneas'
[ "$TAP_RC" = 64 ]; tap_check $? "--project con dos líneas: termina con 64" "status $TAP_RC: $out"
tap_run out 64 "$INST" --role implementer --home "$C1" --project "x <!-- implementer:end --> y"
[ "$TAP_RC" = 64 ]; tap_check $? "--project con la marca de la sección: termina con 64" "status $TAP_RC: $out"
sin_nada "$C1"; tap_check $? "lo inválido no escribe nada"

# --- Idempotente: correrlo dos veces deja una sola sección; cambiar de proyecto la reemplaza.
CASA="$TMP/casa-implementer"
cp "$CASA/SOUL.md" "$TMP/soul-1"
tap_run out 0 "$INST" --role implementer --home "$CASA" --project poncho
cmp -s "$TMP/soul-1" "$CASA/SOUL.md"; tap_check $? "dos corridas: SOUL.md no cambia"
tap_run out 0 "$INST" --role implementer --home "$CASA" --project otro
tap_run n 0 python3 "$TMP/cuenta.py" "implementer:begin" "$CASA/SOUL.md"
[ "$n" = 1 ]; tap_check $? "otro proyecto: queda una sola sección" "veces: $n"
grep -qF "otro" "$CASA/SOUL.md" && ! grep -qF "**poncho**" "$CASA/SOUL.md"; tap_check $? "otro proyecto: reemplaza el nombre del proyecto"
grep -qF "Lo que escribió la persona." "$CASA/SOUL.md"; tap_check $? "otro proyecto: conserva lo que había"

# --- Una casa con otra skill ya puesta no la pierde.
C2="$TMP/casa-con-skill"; nueva_casa "$C2"; mkdir -p "$C2/skills/mia"; echo mia >"$C2/skills/mia/SKILL.md"
tap_run out 0 "$INST" --role reviewer --home "$C2" --project poncho
[ -f "$C2/skills/mia/SKILL.md" ]; tap_check $? "otra skill de la casa: sigue ahí"

# --- SOUL.md roto: 65 sin escribir nada.
C3="$TMP/casa-soul-roto"; nueva_casa "$C3"; printf '# x\n<!-- reviewer:begin -->\nsin fin\n' >"$C3/SOUL.md"
cp "$C3/SOUL.md" "$TMP/soul-roto"
tap_run out 65 "$INST" --role reviewer --home "$C3" --project poncho
[ "$TAP_RC" = 65 ]; tap_check $? "SOUL.md con begin y sin end: termina con 65" "status $TAP_RC: $out"
cmp -s "$TMP/soul-roto" "$C3/SOUL.md" && [ ! -e "$C3/skills/rotate-room-chat" ]; tap_check $? "SOUL.md roto: no escribe nada"

# --- Un kit sin rotate-room-chat: 66 sin escribir.
KIT2="$TMP/kit-sin-rotar"
mkdir -p "$KIT2/scripts/agents"
cp "$RAIZ/scripts/agents/install-role-bot.sh" "$KIT2/scripts/agents/install-role-bot.sh"
git -C "$KIT2" init -q
C4="$TMP/casa-kit-sin-rotar"; nueva_casa "$C4"
tap_run out 66 "$KIT2/scripts/agents/install-role-bot.sh" --role implementer --home "$C4" --project poncho
[ "$TAP_RC" = 66 ]; tap_check $? "kit sin rotate-room-chat: termina con 66" "status $TAP_RC: $out"
sin_nada "$C4"; tap_check $? "kit sin rotate-room-chat: no escribe nada"

# --- Un paso posterior que falla: con una rotate-room-chat ya instalada, si no se puede poner SOUL.md vuelve la anterior.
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
C5="$TMP/casa-falla-soul"; nueva_casa "$C5"
mkdir -p "$C5/skills/rotate-room-chat"; printf 'vieja\n' >"$C5/skills/rotate-room-chat/SKILL.md"
tap_run out 73 env PYTHONPATH="$TMP/falla-soul" "$INST" --role implementer --home "$C5" --project poncho
[ "$TAP_RC" = 73 ]; tap_check $? "falla un paso posterior: termina con 73" "status $TAP_RC: $out"
grep -qx vieja "$C5/skills/rotate-room-chat/SKILL.md" && [ ! -e "$C5/skills/rotate-room-chat/pending.py" ]; tap_check $? "falla un paso posterior: vuelve la rotate-room-chat anterior"
[ -z "$(find "$C5/skills" -maxdepth 1 -name '.role-bot-*')" ]; tap_check $? "falla un paso posterior: no deja carpetas temporales"
cmp -s "$TMP/soul-orig" "$C5/SOUL.md"; tap_check $? "falla un paso posterior: no toca SOUL.md"

# --- --dry-run dice qué haría y no escribe nada.
C6="$TMP/casa-dry"; nueva_casa "$C6"
tap_run antes 0 find "$C6" -print
tap_run out 0 "$INST" --role reviewer --home "$C6" --project poncho --dry-run
[ "$TAP_RC" = 0 ]; tap_check $? "dry-run: termina con 0" "status $TAP_RC: $out"
grep -qF "$C6/skills/rotate-room-chat" <<<"$out"; tap_check $? "dry-run: dice dónde copiaría la skill" "$out"
grep -qF "$C6/SOUL.md" <<<"$out"; tap_check $? "dry-run: dice qué SOUL.md tocaría" "$out"
tap_run despues 0 find "$C6" -print
[ "$antes" = "$despues" ]; tap_check $? "dry-run: no crea ni borra archivos"
cmp -s "$TMP/soul-orig" "$C6/SOUL.md"; tap_check $? "dry-run: no toca SOUL.md"

# --- Las reglas del rol van a SOUL.md (kit/ADR-012 D7): el bloque de `sync-rules --role` en el SHA del rules.lock.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
regla() { # regla <id> <status> <applies_to> <scope> <texto>
  mkdir -p "$TMP/reglas/rules"
  printf -- '---\nid: %s\nstatus: %s\norigin: observed\napplies_to: %s\nscope: %s\nclasses: []\nseverity: fix\naccepted: 2026-11-01\n---\n%s\n' "$1" "$2" "$3" "$4" "$5" >"$TMP/reglas/rules/$1.md"
}
git init -q -b main "$TMP/reglas"
printf -- '- id: pr-metadata\n  description: x\n' >"$TMP/reglas/classes.yml"
regla todos accepted '"*"' '"*"' "Regla general v1."
regla impl-uno accepted "[implementer]" '"*"' "Regla del implementer."
regla rev-uno accepted "[reviewer]" '"*"' "Regla del reviewer."
regla enc-uno accepted "[encargado]" '"*"' "Regla del encargado."
regla propuesta proposed '"*"' '"*"' "Regla propuesta."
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
INSTR="$CON/scripts/agents/install-role-bot.sh"
mkdir -p "$CON/.barrilete/rules"
printf 'repo=o/reglas\nsha=%s\n' "$SHA1" >"$CON/.barrilete/rules.lock"
printf -- '---\nid: propia\nstatus: accepted\napplies_to: "*"\nscope: "*"\n---\nRegla propia del proyecto.\n' >"$CON/.barrilete/rules/propia.md"
CR="$TMP/casa-reglas"; nueva_casa "$CR"
tap_run out 0 "$INSTR" --role implementer --home "$CR" --project poncho --rules-url "$TMP/reglas"
[ "$TAP_RC" = 0 ]; tap_check $? "reglas: instala con rules.lock y termina con 0" "status $TAP_RC: $out"
grep -qF 'Regla general v1. (`todos`)' "$CR/SOUL.md"; tap_check $? "reglas: SOUL.md trae las reglas generales del SHA del lock"
grep -qF 'Regla del implementer. (`impl-uno`)' "$CR/SOUL.md"; tap_check $? "reglas: SOUL.md trae las reglas del rol implementer"
grep -qF 'Regla propia del proyecto. (`propia`)' "$CR/SOUL.md"; tap_check $? "reglas: SOUL.md trae las reglas propias del proyecto"
grep -qF "o/reglas@$SHA1" "$CR/SOUL.md"; tap_check $? "reglas: el marcador dice el SHA del lock"
tap_run n 0 python3 "$TMP/cuenta.py" "(rev-uno)" "$CR/SOUL.md"
[ "$n" = 0 ]; tap_check $? "reglas: no entra la regla rev-uno (otro rol o no accepted)" "rev-uno"
tap_run n 0 python3 "$TMP/cuenta.py" "(enc-uno)" "$CR/SOUL.md"
[ "$n" = 0 ]; tap_check $? "reglas: no entra la regla enc-uno (otro rol o no accepted)" "enc-uno"
tap_run n 0 python3 "$TMP/cuenta.py" "(propuesta)" "$CR/SOUL.md"
[ "$n" = 0 ]; tap_check $? "reglas: no entra la regla propuesta (otro rol o no accepted)" "propuesta"
tap_run bloque 0 python3 "$CON/scripts/agents/sync-rules" --root "$CON" --url "$TMP/reglas" --role implementer
tap_run out 0 python3 -c 'import sys; print(sys.argv[1].rstrip("\n") in open(sys.argv[2], encoding="utf-8").read())' "$bloque" "$CR/SOUL.md"
[ "$out" = True ]; tap_check $? "reglas: SOUL.md lleva exactamente el bloque de sync-rules --role implementer"
CRV="$TMP/casa-reglas-rev"; nueva_casa "$CRV"
tap_run out 0 "$INSTR" --role reviewer --home "$CRV" --project poncho --rules-url "$TMP/reglas"
grep -qF 'Regla del reviewer. (`rev-uno`)' "$CRV/SOUL.md" && ! grep -qF '(`impl-uno`)' "$CRV/SOUL.md"; tap_check $? "reglas: el reviewer trae las suyas y no las del implementer"
cp "$CR/SOUL.md" "$TMP/soul-antes"
tap_run out 0 "$INSTR" --role implementer --home "$CR" --project poncho --rules-url "$TMP/reglas"
cmp -s "$CR/SOUL.md" "$TMP/soul-antes"; tap_check $? "reglas: correrlo dos veces no cambia SOUL.md"
printf 'repo=o/reglas\nsha=%s\n' "$SHA2" >"$CON/.barrilete/rules.lock"
tap_run out 0 "$INSTR" --role implementer --home "$CR" --project poncho --rules-url "$TMP/reglas"
tap_run n 0 python3 "$TMP/cuenta.py" "Regla general v2." "$CR/SOUL.md"
tap_run m 0 python3 "$TMP/cuenta.py" "Regla general v1." "$CR/SOUL.md"
[ "$n" = 1 ] && [ "$m" = 0 ]; tap_check $? "reglas: con el lock en v2, SOUL.md trae la v2 y no la v1" "v2: $n v1: $m"
printf 'repo=o/reglas\nsha=%s\n' "0000000000000000000000000000000000000000" >"$CON/.barrilete/rules.lock"
cp "$CR/SOUL.md" "$TMP/soul-antes"
tap_run out 67 "$INSTR" --role implementer --home "$CR" --project poncho --rules-url "$TMP/reglas"
[ "$TAP_RC" = 67 ]; tap_check $? "reglas: un lock que no se puede leer termina con 67" "status $TAP_RC: $out"
cmp -s "$CR/SOUL.md" "$TMP/soul-antes"; tap_check $? "reglas: un lock que no se puede leer no cambia SOUL.md"
printf 'repo=o/reglas\nsha=%s\n' "$SHA1" >"$CON/.barrilete/rules.lock"
C7="$TMP/casa-reglas-dry"; nueva_casa "$C7"
tap_run out 0 "$INSTR" --role implementer --home "$C7" --project poncho --rules-url "$TMP/reglas" --dry-run
grep -qF "(o/reglas@$SHA1)" <<<"$out"; tap_check $? "reglas: dry-run nombra repo@sha de las reglas" "$out"
tap_run n 0 python3 "$TMP/cuenta.py" "rules:begin" "$C7/SOUL.md"
[ "$n" = 0 ]; tap_check $? "reglas: dry-run no escribe el bloque"
# Con rules.lock y sin sync-rules en el kit: 66.
SINSYNC="$TMP/kit-sin-sync"; cp -R "$CON" "$SINSYNC"; rm "$SINSYNC/scripts/agents/sync-rules"
C8="$TMP/casa-sin-sync"; nueva_casa "$C8"
tap_run out 66 "$SINSYNC/scripts/agents/install-role-bot.sh" --role implementer --home "$C8" --project poncho
[ "$TAP_RC" = 66 ]; tap_check $? "rules.lock sin sync-rules: termina con 66" "status $TAP_RC: $out"
sin_nada "$C8"; tap_check $? "rules.lock sin sync-rules: no escribe nada"
# Sin rules.lock (el KIT de arriba no tiene): instala sin bloque y avisa.
C9="$TMP/casa-sin-lock"; nueva_casa "$C9"
tap_run out 0 "$INST" --role implementer --home "$C9" --project poncho
grep -qF "rules.lock" <<<"$out"; tap_check $? "sin rules.lock: avisa que no hay reglas que copiar" "$out"
tap_run n 0 python3 "$TMP/cuenta.py" "rules:begin" "$C9/SOUL.md"
[ "$n" = 0 ]; tap_check $? "sin rules.lock: SOUL.md no lleva bloque de reglas"

# --- 443. El índice de la memoria compartida va a SOUL.md y la copia del repo a memory-repo/ (kit/ADR-012 D7, D8).
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/memory-fixture.sh"
crear_memoria "$TMP/memoria"
cp "$RAIZ/scripts/agents/memory-index" "$CON/scripts/agents/memory-index"
candado "$CON" "$MEM1"
inst443() { tap_run out "$1" "$INSTR" --role implementer --home "$2" --project poncho --rules-url "$TMP/reglas" --memory-url "$TMP/memoria" "${@:3}"; }
C51="$TMP/casa-memoria"; nueva_casa "$C51"
inst443 0 "$C51"
[ "$TAP_RC" = 0 ]; tap_check $? "443 rol: instala con memory.lock y termina con 0" "status $TAP_RC: $out"
grep -qxF -- '- `uno` (decision): Primera línea de uno.' "$C51/SOUL.md"; tap_check $? "443 rol: SOUL.md trae el índice"
grep -qF "$C51/memory-repo/barrilete/<id>.md" "$C51/SOUL.md"; tap_check $? "443 rol: SOUL.md dice dónde está la copia"
[ -f "$C51/memory-repo/barrilete/uno.md" ] && [ ! -e "$C51/memory-repo/barrilete/tres.md" ]; tap_check $? "469 rol: deja la copia del SHA del lock"
cp "$C51/SOUL.md" "$TMP/soul-antes"
inst443 0 "$C51"
cmp -s "$C51/SOUL.md" "$TMP/soul-antes"; tap_check $? "443 rol: correrlo dos veces no cambia SOUL.md"
# Un paso posterior que falla: vuelve la copia anterior.
candado "$CON" "$MEM2"
tap_run out 73 env PYTHONPATH="$TMP/falla-soul" "$INSTR" --role implementer --home "$C51" --project poncho --rules-url "$TMP/reglas" --memory-url "$TMP/memoria"
[ "$TAP_RC" = 73 ]; tap_check $? "443 rol: falla un paso posterior, termina con 73" "status $TAP_RC: $out"
[ -f "$C51/memory-repo/barrilete/uno.md" ] && [ ! -e "$C51/memory-repo/barrilete/tres.md" ]; tap_check $? "469 rol: falla un paso posterior, vuelve la copia anterior"
inst443 0 "$C51"
grep -qF -- '- `tres` (convention): Primera línea de tres.' "$C51/SOUL.md"; tap_check $? "443 rol: mover el lock actualiza el índice"
candado "$CON" 0000000000000000000000000000000000000000
cp "$C51/SOUL.md" "$TMP/soul-antes"
inst443 67 "$C51"
[ "$TAP_RC" = 67 ]; tap_check $? "443 rol: un memory.lock que no se puede leer termina con 67" "status $TAP_RC: $out"
cmp -s "$C51/SOUL.md" "$TMP/soul-antes"; tap_check $? "443 rol: un memory.lock que no se puede leer no cambia SOUL.md"
candado "$CON" "$MEM1"
C52="$TMP/casa-memoria-dry"; nueva_casa "$C52"
inst443 0 "$C52" --dry-run
grep -qF "(o/memoria@$MEM1)" <<<"$out"; tap_check $? "443 rol: dry-run nombra la versión de la memoria" "$out"
[ ! -e "$C52/memory-repo" ]; tap_check $? "443 rol: dry-run no copia el repo"
# Trabajo local en memory-repo/: el instalador no lo borra.
CL="$TMP/casa-local"; nueva_casa "$CL"
inst443 0 "$CL"
printf 'mío\n' >"$CL/memory-repo/barrilete/nota.md"
inst443 65 "$CL"
[ "$TAP_RC" = 65 ]; tap_check $? "443 rol: una copia con trabajo local no se reemplaza" "status $TAP_RC: $out"
[ -f "$CL/memory-repo/barrilete/nota.md" ]; tap_check $? "443 rol: el archivo local sigue ahí"
# 469. El instalador no escribe nada si el índice pasa el límite, y reemplaza la copia de antes por la de solo el proyecto.
cp "$RAIZ/scripts/agents/memory-index" "$CON/scripts/agents/memory-index"
rama469 "$TMP/memoria" rol-linea; hecho_de_linea "$TMP/memoria" largo 301; sube469 "$TMP/memoria"; LINEA469=$SHA469
rama469 "$TMP/memoria" rol-bloque; rellenar "$TMP/memoria" 17000; sube469 "$TMP/memoria"; BLOQUE469=$SHA469
for limite in "$LINEA469" "$BLOQUE469"; do
  L469="$TMP/casa-limite-$limite"; nueva_casa "$L469"; cp "$L469/SOUL.md" "$TMP/soul-limite"
  candado "$CON" "$limite"
  inst443 67 "$L469"
  [ "$TAP_RC" = 67 ]; tap_check $? "469 rol: un índice pasado de tamaño termina con 67" "status $TAP_RC"
  [ "$TAP_RC" = 67 ] && cmp -s "$L469/SOUL.md" "$TMP/soul-limite"; tap_check $? "469 rol: un índice pasado de tamaño no toca SOUL.md"
  [ "$TAP_RC" = 67 ] && [ ! -e "$L469/memory-repo" ] && [ ! -e "$L469/skills/rotate-room-chat" ]; tap_check $? "469 rol: un índice pasado de tamaño no escribe nada más"
done
candado "$CON" "$MEM1"
V469="$TMP/casa-vieja"; nueva_casa "$V469"
copia_vieja "$V469/memory-repo" "$TMP/memoria" "$MEM1"
inst443 0 "$V469"
[ "$TAP_RC" = 0 ]; tap_check $? "469 rol: una copia de antes sin trabajo local se reemplaza" "status $TAP_RC: $out"
[ -f "$V469/memory-repo/barrilete/uno.md" ] && [ ! -e "$V469/memory-repo/poncho" ] && [ ! -e "$V469/memory-repo/.git" ]; tap_check $? "469 rol: queda solo la carpeta del proyecto"
cuantos_con 'Hecho de otro proyecto.' "$V469/memory-repo"
[ -f "$V469/memory-repo/barrilete/uno.md" ] && [ "$n" = 0 ]; tap_check $? "469 rol: la copia nueva no guarda hechos de otro proyecto" "veces: $n"
for toque in editado nuevo commit rama; do
  V469="$TMP/casa-vieja-$toque"; nueva_casa "$V469"
  copia_vieja "$V469/memory-repo" "$TMP/memoria" "$MEM1"
  ensucia_vieja "$V469/memory-repo" "$toque"
  inst443 65 "$V469"
  [ "$TAP_RC" = 65 ] && queda_vieja "$V469/memory-repo" "$toque"; tap_check $? "469 rol: una copia de antes con trabajo local no se reemplaza" "$toque: status $TAP_RC: $out"
done
rm "$CON/.barrilete/memory.lock"
inst443 0 "$C51"
grep -qF 'memory.lock' <<<"$out"; tap_check $? "443 rol sin memory.lock: avisa" "$out"
tap_run n 0 python3 "$TMP/cuenta.py" 'memory:begin' "$C51/SOUL.md"
[ "$n" = 0 ]; tap_check $? "443 rol sin memory.lock: la sección va sin índice"
# --- #428: the branch of a room worker. Orca names the branch of a worktree it creates (<user>/claude-36-…); the first step that the
# implementer's section puts in every worker spec has to leave it on claude/<n>-…. The step is read from the installed SOUL.md and run
# as it is written there, with the real prepare.sh, in a worktree like Orca's. Local bare remote and a fake gh: no network, no GitHub.
cat >"$TMP/first_step.py" <<'PY'
# first_step.py <SOUL.md> <n>: the prepare.sh command line (a code block line) of the implementer section, with <n> filled in; "" if none.
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
section = text.partition("<!-- implementer:begin -->")[2].partition("<!-- implementer:end -->")[0]
found = re.findall(r"^ {4}(\S*prepare\.sh .*)$", section, re.M)
print(found[0].replace("<n>", sys.argv[2]) if found else "")
PY
mkdir -p "$TMP/bin" "$TMP/issues"
export GH_LOG="$TMP/gh.log" GH_ISSUES="$TMP/issues"
cat >"$TMP/bin/gh" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$GH_LOG"
case "$*" in
  "repo view"*) echo o/r ;;
  "api user"*) echo yo ;;
  api\ repos/o/r/issues/*/dependencies/*) echo '[]' ;;
  api\ repos/o/r/issues/*/parent*) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;;
  api\ repos/o/r/issues/*/comments*) ;;
  api\ repos/o/r/issues/*) cat "$GH_ISSUES/${2##*/}.json" ;;
  "issue edit"*|"pr list"*) ;;
  *) echo "fake gh: $*" >&2; exit 1 ;;
esac
SH
chmod +x "$TMP/bin/gh"
printf '{"state":"open","title":"Do the thing","labels":[],"assignees":[],"html_url":"u","body":"b"}\n' >"$TMP/issues/36.json"
printf '{"state":"open","title":"A new title","labels":[],"assignees":[],"html_url":"u","body":"b"}\n' >"$TMP/issues/37.json"
unset BK_HUMAN AGENT_BRANCH_TYPE
export BASE=main
PATH_BEFORE=$PATH
PATH="$TMP/bin:$PATH"
ROOM="$TMP/room"
tap_run out 0 git init -q --bare -b main "$TMP/room.git"
tap_run out 0 git init -q -b main "$ROOM"
mkdir -p "$ROOM/.claude/skills/implement-issue"
cp "$RAIZ/.claude/skills/implement-issue/prepare.sh" "$ROOM/.claude/skills/implement-issue/prepare.sh"
tap_run out 0 git -C "$ROOM" remote add origin "$TMP/room.git"
tap_run out 0 git -C "$ROOM" add -A
tap_run out 0 git -C "$ROOM" commit -qm base
tap_run out 0 git -C "$ROOM" push -q origin main main:refs/heads/claude/37-old-title
CASA="$TMP/casa-implementer"
WT36="$TMP/orca/trumpetfish"; WT37="$TMP/orca/koi"
tap_run out 0 git -C "$ROOM" worktree add -q -b someone/claude-36-implement-issue "$WT36" main
tap_run out 0 git -C "$ROOM" worktree add -q -b someone/claude-37-implement-issue "$WT37" main

first_step() { # first_step <n>: leaves in STEP the command of the section; without one, a no-op (the branch stays as Orca named it)
  tap_run cmd 0 python3 "$TMP/first_step.py" "$CASA/SOUL.md" "$1"
  STEP=(true); [ -z "$cmd" ] || read -r -a STEP <<<"$cmd"
}
first_step 36
[ "$cmd" = ".claude/skills/implement-issue/prepare.sh 36" ]; tap_check $? "room branch: the implementer section gives the first step of a worker spec" "step: $cmd"
cd "$WT36" || exit 1
tap_run out 0 "${STEP[@]}"
tap_run branch 0 git -C "$WT36" branch --show-current
[[ "$branch" =~ ^claude/36-[a-z0-9-]+$ ]]; tap_check $? "room branch: a worktree that Orca named ends on claude/<n>-<description>" "branch: $branch; $out"
first_step 37
cd "$WT37" || exit 1
tap_run out 0 "${STEP[@]}"
tap_run branch 0 git -C "$WT37" branch --show-current
[ "$branch" = claude/37-old-title ]; tap_check $? "room branch: an issue that already has its branch on origin resumes that one" "branch: $branch; $out"
cd "$RAIZ" || exit 1
PATH=$PATH_BEFORE
unset BASE
grep -qF "git branch --show-current" "$CASA/SOUL.md"; tap_check $? "room branch: the section has the worker check the branch before the PR"
grep -qF "the branch it printed" "$CASA/SOUL.md"; tap_check $? "room branch: the worker compares with the branch prepare.sh printed (claude/<type>/<n>-… is valid too)"
grep -qF "switches to that PR's branch first" "$CASA/SOUL.md"; tap_check $? "room branch: a worker that continues an open PR works on the branch of that PR"
grep -qF -- "--hotfix" "$CASA/SOUL.md"; tap_check $? "room branch: the section says how the step starts a hotfix"
grep -qF -- "--name <desc>" "$CASA/SOUL.md"; tap_check $? "room branch: the section says how the step starts a second PR"
tap_run n 0 python3 "$TMP/cuenta.py" "prepare.sh" "$TMP/casa-reviewer/SOUL.md"
[ "$n" = 0 ]; tap_check $? "room branch: the reviewer section does not carry the step" "lines: $n"
# 443. --help prints the whole header: every comment line from line 2 up to the first line of code, and nothing else.
header=$(awk 'NR==1{next} !/^#/{exit} {sub(/^# ?/, ""); print}' "$INST")
tap_run out 0 "$INST" --help
[ "$out" = "$header" ]; tap_check $? "443 rol: --help prints the whole header" "last line: ${out##*$'\n'}"

tap_done
