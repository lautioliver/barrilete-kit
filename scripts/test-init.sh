#!/usr/bin/env bash
# shellcheck disable=SC2319  # "<condition>; tap_check $?" is the pattern of the tests (tap.sh)
# Tests de init-template.sh sobre una copia de la plantilla, en modo completo y chico:
# lo que AGENTS.md dice que está ignorado lo está, y los scripts de agentes no ensucian el árbol.
# Uso: bash scripts/test-init.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/test-init-XXXXXX")" && pwd -P)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
tap_at_exit "rm -rf \"\$TMP\""
# Uso: <condición>; tap_check $? "descripción"
es() { test "$@"; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# The init and update.py do not run sync-rules here (#290): it clones the rules repo, and these suites do not touch the network.
# Its cases are in scripts/agents/test-sync-rules.sh.
export AGENT_KIT_NO_RULES_SYNC=1
# Ningún git de la prueba corre gc ni mantenimiento automático (#224): ver scripts/agents/git-quiet.sh.
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/git-quiet.sh"
git_quiet_env
cfg=$(git -C "$TMP" config --list 2>/dev/null)
grep -qxF gc.auto=0 <<<"$cfg"; tap_check $? "los git de la prueba no corren gc automático"
grep -qxF maintenance.auto=false <<<"$cfg"; tap_check $? "los git de la prueba no corren mantenimiento automático"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=t@t
unset BASE

# Copia de la plantilla tal como está en el árbol (incluye lo nuevo sin commitear, sin lo ignorado).
copiar() { # copiar <destino>
  mkdir -p "$1"
  (cd "$RAIZ" && git ls-files -z -co --exclude-standard | tar --null -T - -cf -) | (cd "$1" && tar -xf -)
  (cd "$1" && git init -q -b main && git add -A && git commit -qm plantilla)
}

# Las claves del mapa del proyecto, o "(sin mapa)" si no existe: un archivo que falta es una aserción que falla, no un crash de python.
claves_mapa() {
  if [ -f "$1" ]; then python3 -c "import json, sys; print(sorted(json.load(open(sys.argv[1]))))" "$1"; else echo "(sin mapa)"; fi
}

# entrada_bash_junit <mapa>: yes si el mapa tiene una sola entrada bash, con format junit y sin grep sobre {out}; no si no (un mapa ilegible es un error, no un no).
entrada_bash_junit() {
  python3 -c "import json, sys; r = [e for e in json.load(open(sys.argv[1]))['red'] if e['name'] == 'bash']; print('yes' if len(r) == 1 and r[0]['format'] == 'junit' and 'grep' not in r[0]['run'] else 'no')" "$1"
}

# mapa_lista <mapa> required|review <ruta>: True si la ruta está en el array required o en algún review de la sección docs.
mapa_lista() {
  python3 -c "import json, sys; m = json.load(open(sys.argv[1])); l = m['required'] if sys.argv[2] == 'required' else [x for e in m['docs'] for x in e.get('review', [])]; print(sys.argv[3] in l)" "$1" "$2" "$3"
}

for modo in completo chico; do
  p="$TMP/$modo"
  copiar "$p"
  extra=(); [ "$modo" = chico ] && extra=(--small)
  (cd "$p" && ./scripts/init-template.sh Demo main ${extra[@]+"${extra[@]}"} >/dev/null 2>&1); tap_check $? "[<modo>] el init termina bien" "[$modo] el init termina bien"
  (cd "$p" && git add -A && git commit -qm init)

  ! [ -e "$p/scripts/test-init.sh" ]; tap_check $? "[<modo>] el init borra este test (no sirve sin init-template.sh)" "[$modo] el init borra este test (no sirve sin init-template.sh)"
  # El paquete de pi (barrilete-pi) se instala desde la plantilla o npm, no viaja en cada proyecto.
  ! [ -e "$p/packages" ]; tap_check $? "[<modo>] el init no copia packages/ (el paquete de pi) al proyecto" "[$modo] el init no copia packages/ (el paquete de pi) al proyecto"
  # Sin terminal y sin opción, la línea del flujo no se activa (#181), pero flow.py queda en los dos modos.
  [ -f "$p/scripts/agents/flow.py" ] && ! grep -q statusLine "$p/.claude/settings.json" \
    && python3 -c "import json,sys; sys.exit(json.load(open(sys.argv[1]))['flow_line'] is not False)" "$p/.agent-kit.json"
  tap_check $? "[<modo>] sin --flow-line no hay statusLine y .agent-kit.json registra flow_line: false" "[$modo] sin --flow-line no hay statusLine y .agent-kit.json registra flow_line: false"
  ! [ -e "$p/.claude/skills/implement-issue/corpus" ]; tap_check $? "[<modo>] el init borra el corpus de red.sh (son fixtures del kit)" "[$modo] el init borra el corpus de red.sh (son fixtures del kit)"
  ! [ -e "$p/.claude/skills/implement-issue/test-red.sh" ]; tap_check $? "[<modo>] el init borra test-red.sh (corre el corpus: sin él no sirve)" "[$modo] el init borra test-red.sh (corre el corpus: sin él no sirve)"
  ! [ -e "$p/docs/try-the-template.md" ] && ! [ -e "$p/.github/ISSUE_TEMPLATE/5-trial.yml" ]
  tap_check $? "[<modo>] el init borra la guía y el formulario de prueba (son de la plantilla, no del proyecto)" "[$modo] el init borra la guía y el formulario de prueba (son de la plantilla, no del proyecto)"
  ! grep -rq 'try-the-template' "$p"/README*.md; tap_check $? "[<modo>] el README del proyecto no enlaza la guía de prueba borrada" "[$modo] el README del proyecto no enlaza la guía de prueba borrada"
  ! grep -q 'README.es.md\|lang:start' "$p/README.md"; tap_check $? "[<modo>] el README del proyecto no tiene el selector de idioma (lo borra el init)" "[$modo] el README del proyecto no tiene el selector de idioma (lo borra el init)"
  n=$(cd "$p" && git check-ignore .env .env.local scripts/agents/__pycache__ | wc -l | tr -d ' ')
  es "$n" = 3; tap_check $? "[<modo>] .env, .env.local y __pycache__ están ignorados" "[$modo] .env, .env.local y __pycache__ están ignorados"
  c=0; (trap - ERR; cd "$p" && git check-ignore -q .env.example) || c=$?; tap_status "$c" 1; es "$c" -ne 0; tap_check $? "[<modo>] .env.example no está ignorado" "[$modo] .env.example no está ignorado"

  # #324: el proyecto nace con el store local (ADR-007 D2), su directorio ignorado y, también en chico, learning.py y task_events.py.
  [ "$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])) == {"store": "local"})' "$p/.barrilete/learning.json" 2>&1 || :)" = True ]
  tap_check $? "324: [<modo>] .barrilete/learning.json es {\"store\": \"local\"}" "324: [$modo] .barrilete/learning.json es {\"store\": \"local\"}"
  # check-ignore sale con 1 si no ignora: eso es un caso fallido, no un crash (por eso el || : y no tap_run)
  ign=$( (cd "$p" && git check-ignore .barrilete/learning/x 2>&1) || :)
  es "$ign" = .barrilete/learning/x; tap_check $? "324: [<modo>] .barrilete/learning/ está ignorado" "324: [$modo] .barrilete/learning/ está ignorado"
  es -f "$p/scripts/agents/learning.py"; tap_check $? "324: [<modo>] el init deja learning.py" "324: [$modo] el init deja learning.py"
  es -f "$p/scripts/agents/task_events.py"; tap_check $? "324: [<modo>] el init deja task_events.py" "324: [$modo] el init deja task_events.py"
  # Sin learning.py el caso falla (no corre: python3 saldría con 2, que tap_run toma por un crash)
  c=1
  if [ -f "$p/scripts/agents/learning.py" ]; then
    d=$PWD; cd "$p" || exit 2
    tap_run out 0 env -u BK_TASK_DIR python3 scripts/agents/learning.py emit check_run rule_id=r-init outcome=pass; c=$TAP_RC
    cd "$d" || exit 2
  fi
  es "$c" = 0; tap_check $? "324: [<modo>] learning.py emit funciona en el proyecto nuevo" "324: [$modo] learning.py emit funciona en el proyecto nuevo"
  es -s "$p/.barrilete/learning/events.jsonl"; tap_check $? "324: [<modo>] el evento queda en .barrilete/learning/events.jsonl" "324: [$modo] el evento queda en .barrilete/learning/events.jsonl"
  es -z "$(git -C "$p" status --porcelain)"; tap_check $? "324: [<modo>] emitir no deja nada para commitear" "324: [$modo] emitir no deja nada para commitear"

  echo "SECRET=x" >"$p/.env"
  if [ -f "$p/scripts/agents/verify.py" ]; then
    s=$(cd "$p" && python3 scripts/agents/verify.py --list 2>&1)
    ! grep -q '\.env\|__pycache__' <<<"$s"; tap_check $? "[<modo>] verify.py no lista .env ni __pycache__" "[$modo] verify.py no lista .env ni __pycache__"
  fi
  # Completo: el mapa trae TODO de ejemplo y check-docs falla a propósito hasta que el proyecto los completa;
  # lo que no puede fallar son los links, rutas ni índices. Chico: su mapa mínimo (solo red) y tiene que pasar entero.
  c=0; s=$(trap - ERR; cd "$p" && python3 scripts/agents/check-docs.py 2>&1) || c=$?; tap_status "$c" "$([ "$modo" = chico ] && echo 0 || echo 1)"
  # La salida tiene que ser la del check (un resumen), nunca un traceback: un traceback no menciona esos errores y el grep de abajo pasaría igual.
  ! grep -q Traceback <<<"$s" && grep -q '^Docs ' <<<"$s"; tap_check $? "[<modo>] check-docs.py del proyecto recién creado termina con su resumen, sin Traceback" "[$modo] check-docs.py del proyecto recién creado termina con su resumen, sin Traceback"
  if [ "$modo" = chico ]; then es "$c" -eq 0; else ! grep -q 'missing path\|broken link\|missing from the index\|does not exist' <<<"$s"; fi
  tap_check $? "[<modo>] check-docs.py del proyecto recién creado no marca links, rutas ni índices rotos" "[$modo] check-docs.py del proyecto recién creado no marca links, rutas ni índices rotos"
  [ -f "$p/docs/decisions/README.md" ] && ! ls "$p"/docs/decisions/ADR-001-* >/dev/null 2>&1 && ! grep -rq 'ADR-001-language-labels' "$p/docs" "$p/README.md"
  tap_check $? "[<modo>] el init no instala los ADRs del kit (Ámbito: kit) ni sus líneas en los índices" "[$modo] el init no instala los ADRs del kit (Ámbito: kit) ni sus líneas en los índices"
  grep -q 'TODO:.*ADR-001' "$p/docs/README.md"; tap_check $? "[<modo>] docs/README.md conserva el TODO del primer ADR del proyecto" "[$modo] docs/README.md conserva el TODO del primer ADR del proyecto"
  # Los ADRs del kit que se instalan (ADR-002) viven en docs/decisions/kit/: la numeración del proyecto en docs/decisions/ queda libre.
  [ -f "$p/docs/decisions/kit/ADR-002-structured-red-validation.md" ] && ! ls "$p"/docs/decisions/kit/*.es.md >/dev/null 2>&1 && ! ls "$p"/docs/decisions/ADR-002-* >/dev/null 2>&1
  tap_check $? "[<modo>] el init conserva docs/decisions/kit/ADR-002 (sin hermano .es.md) y no deja ADRs sueltos en docs/decisions/" "[$modo] el init conserva docs/decisions/kit/ADR-002 (sin hermano .es.md) y no deja ADRs sueltos en docs/decisions/"
  # #143: con base main, "neither to `main` nor to `main`" / "ni a `main` ni a `main`" no puede quedar: el reemplazo cambia la frase entera.
  # shellcheck disable=SC2016  # backticks de Markdown, literales
  ! grep -rEq 'nor to `main`|ni a `main` ni a `main`|neither to `main`|ni a `main` ni' --exclude-dir=.git "$p"; tap_check $? "[<modo>] con base main no queda 'ni a main ni a main' (ni 'neither to main nor to main')" "[$modo] con base main no queda 'ni a main ni a main' (ni 'neither to main nor to main')"
  # #143: lo que es del kit (su ADR-001, el instalador, la épica #33, el CHANGELOG del kit) no viaja a la documentación instalada.
  grep -rEn "kit's .ADR-001|ADR-001. del kit|install\.py|#122|[eé]pic(a)? #33|kit's .CHANGELOG|CHANGELOG.md. del kit|\-\-lang" --include='*.md' --include='*.py' --include='*.txt' "$p/docs" "$p/AGENTS.md" "$p/.claude/skills" "$p/.claude/agents" 2>/dev/null | grep -v '/test-[a-z-]*\.sh:' >"$TMP/kit-$modo.txt" || true  # no line is the good result
  es ! -s "$TMP/kit-$modo.txt"; tap_check $? "[<modo>] la documentación instalada no cita el ADR-001 del kit, install.py, #122, la épica #33 ni --lang" "[$modo] la documentación instalada no cita el ADR-001 del kit, install.py, #122, la épica #33 ni --lang"
  [ -s "$TMP/kit-$modo.txt" ] && sed 's/^/       /' "$TMP/kit-$modo.txt" | head -5
  es -z "$(cd "$p" && git status --porcelain)"; tap_check $? "[<modo>] después de correr los scripts, git status queda limpio" "[$modo] después de correr los scripts, git status queda limpio"
  if [ "$modo" = chico ]; then
    # #152: el modo chico declara el rojo en un mapa mínimo que solo tiene la sección red (decidido en el ADR-002, D2).
    k=$(claves_mapa "$p/docs/agents-map.json"); [ "$k" = "['red']" ]; tap_check $? "[<modo>] el modo chico deja un docs/agents-map.json mínimo con solo la sección red" "[$modo] el modo chico deja un docs/agents-map.json mínimo con solo la sección red"
    [ "$(entrada_bash_junit "$p/docs/agents-map.json")" = yes ]; tap_check $? "225: [<modo>] la entrada bash del modo chico es format junit y no revisa {out} con grep" "225: [$modo] la entrada bash del modo chico es format junit y no revisa {out} con grep"
    [ -f "$p/docs/agents-map.json" ] && ! grep -q '"name": "init"' "$p/docs/agents-map.json"; tap_check $? "[<modo>] el mapa mínimo del modo chico no trae la verificación init" "[$modo] el mapa mínimo del modo chico no trae la verificación init"
    # #188: el modo chico borra orchestrate, los agentes y el contrato; su mapa no trae la categoría sensible agents ni ninguna sensitive (que check-docs lo acepte lo exige el assert de salida 0 del modo chico, más arriba).
    tipos=$(python3 -c "import json,sys; print(' '.join(s['type'] for s in json.load(open(sys.argv[1])).get('sensitive', [])))" "$p/docs/agents-map.json"); [ -z "$tipos" ]; tap_check $? "188: [<modo>] el mapa del modo chico no trae categorías sensitive (ni agents)" "188: [$modo] el mapa del modo chico no trae categorías sensitive (ni agents) (tipos: $tipos)"
  else
    python3 -c "import json,sys; r=json.load(open('$p/docs/agents-map.json'))['red']; sys.exit(0 if r and all('{out}' in e['run'] and e['format'] == 'junit' for e in r) else 1)" 2>/dev/null; tap_check $? "[<modo>] el mapa instalado trae la sección red por defecto (bash con {out})" "[$modo] el mapa instalado trae la sección red por defecto (bash con {out})"
    [ "$(entrada_bash_junit "$p/docs/agents-map.json")" = yes ]; tap_check $? "225: [<modo>] la entrada bash del mapa instalado es format junit y no revisa {out} con grep" "225: [$modo] la entrada bash del mapa instalado es format junit y no revisa {out} con grep"
    ! grep -q '^- docs/agents-map.json: red' <<<"$s"; tap_check $? "[<modo>] check-docs del proyecto recién creado no rechaza la sección red por defecto" "[$modo] check-docs del proyecto recién creado no rechaza la sección red por defecto"
    python3 -c "import json,sys; sys.exit(1 if any(v.get('name') == 'red' for v in json.load(open('$p/docs/agents-map.json')).get('verify', [])) else 0)" 2>/dev/null; tap_check $? "[<modo>] el init saca del mapa la verificación red (apuntaba al corpus y a test-red.sh borrados)" "[$modo] el init saca del mapa la verificación red (apuntaba al corpus y a test-red.sh borrados)"
    ! grep -q '"name": "init"' "$p/docs/agents-map.json"; tap_check $? "[<modo>] el init saca del mapa la verificación init (su test ya no existe)" "[$modo] el init saca del mapa la verificación init (su test ya no existe)"
    ! grep -q 'ADR-001\|CHANGELOG' "$p/docs/agents-map.json"; tap_check $? "[<modo>] el init saca del mapa lo que ignora de los archivos del kit (no debe ocultar el ADR-001 del proyecto)" "[$modo] el init saca del mapa lo que ignora de los archivos del kit (no debe ocultar el ADR-001 del proyecto)"
  fi
done
grep -q '"name": "init"' "$RAIZ/docs/agents-map.json"; tap_check $? "la plantilla sin inicializar conserva la verificación init"
[ -f "$RAIZ/docs/try-the-template.md" ] && grep -q 'try-the-template.md' "$RAIZ/README.md" \
  && grep -q '5-trial.yml' "$RAIZ/docs/try-the-template.md"
tap_check $? "la plantilla trae la guía de prueba, enlazada desde el README, y la guía lleva al formulario"
# Los pasos del formulario son los de la guía, con el mismo número y nombre.
python3 - "$RAIZ" <<'PY'
import re, sys
raiz = sys.argv[1]
guia = re.findall(r"^(\d+)\. \*\*([^*:]+):?\*\*", open(f"{raiz}/docs/try-the-template.md", encoding="utf-8").read(), re.M)
form = re.findall(r"^ +- \"?(\d+)\. ([^\"\n]+)\"?$", open(f"{raiz}/.github/ISSUE_TEMPLATE/5-trial.yml", encoding="utf-8").read(), re.M)
sys.exit(0 if guia and [(n, t.strip()) for n, t in guia] == [(n, t.strip()) for n, t in form] else 1)
PY
tap_check $? "los pasos del formulario de prueba coinciden con los de la guía"

# docs.yml (#101) y labels.yml (#103) corren en los pushes a main de la plantilla, y el init deja el filtro de cada modo.
# En chico, los workflows vienen de profiles/small/ y ya tienen [<BASE_BRANCH>]: el loop no tiene nada que sacar.
# main/develop y chico se prueban en el loop de abajo; acá, solo el modo releases.
for w in docs labels; do
  grep -Eq '^    branches: \[main, <BASE_BRANCH>\]$' "$RAIZ/.github/workflows/$w.yml"
  tap_check $? "la plantilla corre <w>.yml en los pushes a main" "la plantilla corre $w.yml en los pushes a main"
done
p="$TMP/ramas-releases"
copiar "$p"
(cd "$p" && ./scripts/init-template.sh Demo develop releases >/dev/null 2>&1); tap_check $? "[completo develop releases] el init termina bien"
for w in docs labels; do
  grep -qxF "    branches: [main, develop, 'release/**']" "$p/.github/workflows/$w.yml" && ! grep -q 'for the template itself' "$p/.github/workflows/$w.yml"
  tap_check $? "[completo develop releases] <w>.yml corre en los pushes a [main, develop, 'release/**']" "[completo develop releases] $w.yml corre en los pushes a [main, develop, 'release/**']"
done

# #143: la frase "nunca mergea, ni a <base> ni a main": con base main la frase entera cambia; con otra base queda con las dos ramas.
# shellcheck disable=SC2016  # backticks de Markdown, literales
con_main='not even to `main`'
# shellcheck disable=SC2016
con_otra='neither to `develop` nor to `main`'
p="$TMP/lim-main"; copiar "$p"
(cd "$p" && ./scripts/init-template.sh Demo main >/dev/null 2>&1)
grep -qF "$con_main" "$p/.claude/skills/implement-issue/SKILL.md"; tap_check $? "[base main] implement-issue dice '<con_main>' (la frase entera, no 'main' dos veces)" "[base main] implement-issue dice '$con_main' (la frase entera, no 'main' dos veces)"
p="$TMP/lim-develop"; copiar "$p"
(cd "$p" && ./scripts/init-template.sh Demo develop >/dev/null 2>&1)
grep -qF "$con_otra" "$p/.claude/skills/implement-issue/SKILL.md"; tap_check $? "[base develop] implement-issue conserva '<con_otra>'" "[base develop] implement-issue conserva '$con_otra'"

# The kit is English-only (#456): --lang es is rejected, with a clear message and without touching anything. The init keeps
# the --lang branch because the update.py and grow.py of the installed projects pass `--lang <language>`: `en` has to go on
# working, and `es` has to stop there (without the branch they would install in English over the Spanish files).
grep -Eq '^\s*--lang\)' "$RAIZ/scripts/init-template.sh"; tap_check $? "456: the init keeps the --lang) branch that the update.py of installed projects looks for"
for malo in "--lang es" "--lang=es" "--small --lang es"; do
  p="$TMP/lang-es"; rm -rf "$p"; copiar "$p"
  c=0
  # shellcheck disable=SC2086  # $malo is split on purpose
  s=$(trap - ERR; cd "$p" && ./scripts/init-template.sh Demo $malo 2>&1) || c=$?; tap_status "$c" 1
  [ "$c" -eq 1 ]; tap_check $? "456: the init rejects <option>" "456: the init rejects '$malo'"
  grep -q 'English-only' <<<"$s"; tap_check $? "456: the message of <option> says that the kit is English-only" "456: the message of '$malo' says that the kit is English-only"
  [ -z "$(git -C "$p" status --porcelain)" ]; tap_check $? "456: <option> does not touch any file" "456: '$malo' does not touch any file"
done
for modo in completo chico; do
  p="$TMP/lang-en-$modo"; copiar "$p"
  extra=(); [ "$modo" = chico ] && extra=(--small)
  (cd "$p" && ./scripts/init-template.sh Demo main --lang en ${extra[@]+"${extra[@]}"} >/dev/null 2>&1); tap_check $? "456: [<modo>] --lang en still works (the update.py of installed projects passes it)" "456: [$modo] --lang en still works"
  [ "$(python3 -c "import json, sys; print('language' in json.load(open(sys.argv[1])))" "$p/.agent-kit.json")" = False ]; tap_check $? "456: [<modo>] .agent-kit.json has no language" "456: [$modo] .agent-kit.json has no language"
  [ -z "$(find "$p" -name '*.es.*' -not -path '*/.git/*')" ]; tap_check $? "456: [<modo>] the project has no .es file (nor README.es.md)" "456: [$modo] the project has no .es file (nor README.es.md)"
done
if [ -f "$TMP/lang-en-completo/docs/agents-map.json" ]; then sobra=$(grep -c '"parity\|\.es\.\|i18n' "$TMP/lang-en-completo/docs/agents-map.json" || :); else sobra=missing; fi
[ "$sobra" = 0 ]; tap_check $? "456: the map of the project has no parity switch nor .es paths" "456: the map of the project has no parity switch nor .es paths ($sobra)"
! grep -E '^USO=' "$RAIZ/scripts/init-template.sh" | grep -q -- '--lang'; tap_check $? "456: the usage of the init does not offer --lang"

# Los agentes: Claude Code carga todo .md de .claude/agents/, así que cada name: tiene que aparecer una sola vez.
p="$TMP/real-completo"
copiar "$p"
(cd "$p" && ./scripts/init-template.sh Demo main >/dev/null 2>&1); tap_check $? "[real completo] el init termina bien" "[real completo] el init termina bien"
! [ -e "$p/.claude/skills/implement-issue/corpus" ]; tap_check $? "[real completo] no queda implement-issue/corpus" "[real completo] no queda implement-issue/corpus"
nombres=$(grep -h '^name:' "$p"/.claude/agents/*.md); repetidos=$(sort <<<"$nombres" | uniq -d); sueltos=$(find "$p/.claude/agents" -name '*.es.md')
if [ -z "$repetidos" ] && [ "$(wc -l <<<"$nombres" | tr -d ' ')" = 3 ] && [ -z "$sueltos" ]; then r=0; else r=1; fi
tap_check $r "[real completo] cada name: aparece una sola vez en .claude/agents/ (3 agentes, ningún .es.md)" "[real completo] cada name: aparece una sola vez en .claude/agents/ (3 agentes, ningún .es.md)"
! [ -e "$p/.claude/i18n" ]; tap_check $? "[real completo] no queda .claude/i18n" "[real completo] no queda .claude/i18n"
# La regla de la rama base (<BRANCH_RULE>) va en inglés en AGENTS.md y en la convención.
regla='Only permanent branch'; otra='Única rama permanente'
if grep -q "$regla" "$p/AGENTS.md" && grep -q "$regla" "$p/docs/github-naming-convention.md" && ! grep -rq "$otra" "$p/AGENTS.md" "$p/docs"; then r=0; else r=1; fi
tap_check $r "[real completo] <BRANCH_RULE> sale en inglés (AGENTS.md y la convención)" "[real completo] <BRANCH_RULE> sale en inglés (AGENTS.md y la convención)"
# #175: con el mapa completado (sin los TODO de ejemplo), check-docs pasa entero: ningún enlace nombra un .es.md que el init borra.
out=""
tap_run out 0 python3 - "$p" <<'PYEOF'
import re, subprocess, sys
p = sys.argv[1]
mapa = p + "/docs/agents-map.json"
t = open(mapa, encoding="utf-8").read()
t = t.replace('"TODO/', '"?TODO/')
t = re.sub(r'("run": ")TODO[^"]*', r'\1true', t)
open(mapa, "w", encoding="utf-8").write(t)
r = subprocess.run([sys.executable, "scripts/agents/check-docs.py"], cwd=p, capture_output=True, text=True)
print(r.stdout + r.stderr)
# 0 y 1 son el veredicto del check; cualquier otro código (un crash) sale tal cual y el test se detiene
sys.exit(r.returncode if r.returncode not in (0, 1) else 0)
PYEOF
tap_no_traceback "$out"
grep -q '^Docs OK\.' <<<"$out"; tap_check $? "[real completo] check-docs pasa con el mapa completado (ningún enlace a un .es.md borrado)" "[real completo] check-docs pasa con el mapa completado (ningún enlace a un .es.md borrado)"
grep -q 'You are the implementer' "$p/.claude/agents/implementer.md" && grep -q '^# Implement an issue' "$p/.claude/skills/implement-issue/SKILL.md"
tap_check $? "[real completo] el agente y la skill quedan en inglés"
# Plantillas de .github/ (#115, parte 3): la del PR, las de issue y los labels, en inglés.
for modo in completo chico; do
  p="$TMP/gh-$modo"
  copiar "$p"
  extra=(); [ "$modo" = chico ] && extra=(--small)
  (cd "$p" && ./scripts/init-template.sh Demo main ${extra[@]+"${extra[@]}"} >/dev/null 2>&1); tap_check $? "[<modo> .github] el init termina bien" "[$modo .github] el init termina bien"
  pr='## What changes'; otro='## Qué cambia'; bug='What happens'; label='Something does not work as defined'; otro_label='Algo no funciona como está definido'
  if grep -qF "$pr" "$p/.github/pull_request_template.md" && ! grep -qF "$otro" "$p/.github/pull_request_template.md"; then r=0; else r=1; fi
  tap_check $r "[<modo> .github] la plantilla del PR está en inglés" "[$modo .github] la plantilla del PR está en inglés"
  if [ "$modo" = completo ]; then
    if grep -qF "$bug" "$p/.github/ISSUE_TEMPLATE/1-bug.yml"; then r=0; else r=1; fi
    tap_check $r "[<modo> .github] el formulario de bug está en inglés" "[$modo .github] el formulario de bug está en inglés"
    if grep -qF "$label" "$p/.github/labels.yml" && ! grep -qF "$otro_label" "$p/.github/labels.yml"; then r=0; else r=1; fi
    tap_check $r "[<modo> .github] las descripciones de labels.yml están en inglés" "[$modo .github] las descripciones de labels.yml están en inglés"
    n=$(cd "$p/.github/ISSUE_TEMPLATE" && printf '%s ' * )
    es "$n" = "1-bug.yml 2-feature.yml 3-task.yml 4-audit.yml config.yml "; tap_check $? "[<modo> .github] ISSUE_TEMPLATE queda con los 4 formularios y config.yml (sin 5-trial ni duplicados)" "[$modo .github] ISSUE_TEMPLATE queda con los 4 formularios y config.yml (sin 5-trial ni duplicados)"
  else
    ! [ -e "$p/.github/ISSUE_TEMPLATE" ]; tap_check $? "[<modo> .github] el modo chico no tiene formularios de issue (los borra su DELETE)" "[$modo .github] el modo chico no tiene formularios de issue (los borra su DELETE)"
  fi
  es -z "$(find "$p/.github" \( -name '*.es.*' -o -name i18n \) | head -1)"; tap_check $? "[<modo> .github] no queda ningún .es.* ni .github/i18n" "[$modo .github] no queda ningún .es.* ni .github/i18n"
  # Los literales que lee el CI: el inglés es el vigente (los alias en español los acepta el workflow, no la plantilla).
  grep -q 'Red before implementing' "$p/.github/pull_request_template.md" && grep -q 'no tests: <reason>' "$p/.github/pull_request_template.md"
  tap_check $? "[<modo> .github] la plantilla del PR nombra los literales ingleses del CI (Red before implementing, no tests)" "[$modo .github] la plantilla del PR nombra los literales ingleses del CI (Red before implementing, no tests)"
done
grep -q 'Audit <area>: <finding>' "$TMP/gh-completo/.github/ISSUE_TEMPLATE/4-audit.yml"; tap_check $? "[completo .github] el formulario de auditoría usa 'Audit <area>: <finding>'"
# Los ajustes del perfil chico sobre la plantilla del PR (sin label business-logic).
if ! grep -q 'business-logic' "$TMP/gh-chico/.github/pull_request_template.md"; then r=0; else r=1; fi
tap_check $r "[chico .github] la plantilla del PR no pide el label business-logic"
# --small gana al archivo completo (las skills chicas, de 63, 32 y 20 líneas, no las completas).
p="$TMP/real-chico"
copiar "$p"
(cd "$p" && ./scripts/init-template.sh Demo main --small >/dev/null 2>&1); tap_check $? "[real chico] el init termina bien" "[real chico] el init termina bien"
! [ -e "$p/.claude/skills/implement-issue/corpus" ]; tap_check $? "[real chico] no queda implement-issue/corpus" "[real chico] no queda implement-issue/corpus"
# #152: el proyecto chico trae el mapa mínimo (solo red) y check-docs lo acepta.
k=$(claves_mapa "$p/docs/agents-map.json"); [ "$k" = "['red']" ]; tap_check $? "[real chico] docs/agents-map.json tiene solo la sección red" "[real chico] docs/agents-map.json tiene solo la sección red"
(cd "$p" && python3 scripts/agents/check-docs.py >/dev/null 2>&1); tap_check $? "[real chico] check-docs pasa con el mapa mínimo, sin agents_map.py" "[real chico] check-docs pasa con el mapa mínimo, sin agents_map.py"
for sk in implement-issue create-issue update-docs; do
  # El init reemplaza los marcadores (<BASE_BRANCH>…): se comparan con esa sustitución.
  cmp -s <(sed 's/<BASE_BRANCH>/main/g; s/<PROJECT>/Demo/g' "$RAIZ/profiles/small/.claude/skills/$sk/SKILL.md") "$p/.claude/skills/$sk/SKILL.md"
  tap_check $? "[real chico] <sk> es la del perfil chico (contenido igual)" "[real chico] $sk es la del perfil chico (contenido igual)"
done
# Los archivos del perfil que tienen una versión completa (AGENTS.md, docs/README.md, la convención, llms.txt) siguen siendo los suyos.
for f in AGENTS.md docs/README.md docs/github-naming-convention.md docs/llms.txt docs/architecture.md; do
  # El init también reemplaza <DATE>, <BRANCH_RULE> y <COMMIT_LANG>: se compara el largo y el título.
  src="$RAIZ/profiles/small/$f"
  if [ "$(wc -l <"$src" | tr -d ' ')" = "$(wc -l <"$p/$f" | tr -d ' ')" ] && [ "$(head -1 "$src" | sed 's/<PROJECT>/Demo/')" = "$(head -1 "$p/$f")" ]; then r=0; else r=1; fi
  tap_check $r "[real chico] <f> es el del perfil chico (mismo largo y título)" "[real chico] $f es el del perfil chico (mismo largo y título)"
done
# Nada en el idioma equivocado: ni la regla de la rama base, ni las secciones de AGENTS.md que nombran las skills.
marcas='Qué es|Autonomía|Consulta antes|Única rama|Los PRs de trabajo|Cuerpo del PR|Convenci[oó]n de GitHub|Documentación de'
grep -q '^## Agent autonomy' "$p/AGENTS.md" && grep -q 'Agent autonomy' "$p/.claude/skills/debug/SKILL.md"
tap_check $? "[real chico] AGENTS.md tiene la sección que nombran las skills (Agent autonomy)"
if grep -rEq "$marcas" "$p/AGENTS.md" "$p/docs" "$p/.claude/skills" 2>/dev/null; then r=1; else r=0; fi
tap_check $r "[real chico] ningún archivo del perfil chico mezcla el otro idioma (AGENTS.md, docs/, skills)" "[real chico] ningún archivo del perfil chico mezcla el otro idioma (AGENTS.md, docs/, skills)"
regla='Only permanent branch'
grep -q "$regla" "$p/AGENTS.md" && grep -q "$regla" "$p/docs/github-naming-convention.md"; tap_check $? "[real chico] <BRANCH_RULE> sale en inglés" "[real chico] <BRANCH_RULE> sale en inglés"
d='Something does not work as it should'
grep -qF "$d" "$p/.github/labels.yml"; tap_check $? "[real chico] las descripciones de labels.yml están en inglés" "[real chico] las descripciones de labels.yml están en inglés"
# shellcheck disable=SC2016
grep -qF 'the PR says so in "Business logic affected"' "$p/docs/decisions/README.md"; tap_check $? "[real chico] docs/decisions/README.md cita el encabezado vigente de la plantilla del PR"
largos=$(wc -l <"$p/.claude/skills/implement-issue/SKILL.md" | tr -d ' ')/$(wc -l <"$p/.claude/skills/create-issue/SKILL.md" | tr -d ' ')/$(wc -l <"$p/.claude/skills/update-docs/SKILL.md" | tr -d ' ')
if [ "$largos" = 63/32/20 ]; then r=0; else r=1; fi
tap_check $r "[real chico] implement-issue, create-issue y update-docs tienen el largo del perfil (63, 32, 20)" "[real chico] implement-issue, create-issue y update-docs tienen el largo del perfil (63, 32, 20)"
! [ -e "$p/.claude/agents" ] && ! [ -e "$p/.claude/i18n" ]; tap_check $? "[real chico] sin agentes ni .claude/i18n" "[real chico] sin agentes ni .claude/i18n"
# R-6 (ADR-001, enmienda de #456): la descripción de los commits y de los títulos de PR va en inglés en los proyectos. El kit
# se queda con descripciones en español (lo dice su AGENTS.md en un bloque template: que el init borra).
for modo in completo chico; do
  lengua=English
  p="$TMP/commitlang-$modo"
  copiar "$p"
  extra=(); [ "$modo" = chico ] && extra=(--small)
  (cd "$p" && ./scripts/init-template.sh Demo main ${extra[@]+"${extra[@]}"} >/dev/null 2>&1); tap_check $? "[<modo> R-6] el init termina bien" "[$modo R-6] el init termina bien"
  ! grep -rq '<COMMIT_LANG>' "$p" --exclude-dir=.git; tap_check $? "[<modo> R-6] no queda ningún <COMMIT_LANG> sin reemplazar" "[$modo R-6] no queda ningún <COMMIT_LANG> sin reemplazar"
  grep -Eq "description in $lengua" "$p/AGENTS.md"; tap_check $? "[<modo> R-6] AGENTS.md fija la descripción de los commits en <lengua>" "[$modo R-6] AGENTS.md fija la descripción de los commits en $lengua"
  titulo='Structured validation of the red test'
  k="$p/docs/decisions/kit/ADR-002-structured-red-validation.md"
  [ -f "$k" ] && grep -qF "$titulo" "$k" && ! ls "$p"/docs/decisions/kit/*.es.md >/dev/null 2>&1
  tap_check $? "[<modo>] docs/decisions/kit/ADR-002 queda en inglés y sin .es.md" "[$modo] docs/decisions/kit/ADR-002 queda en inglés y sin .es.md"
  if [ "$modo" = completo ]; then
    grep -Eq "is written in $lengua" "$p/docs/github-naming-convention.md" && grep -Eq "the description in $lengua" "$p/.claude/skills/git-workflow/SKILL.md"
    tap_check $? "[<modo> R-6] la convención y la skill git-workflow dicen <lengua>" "[$modo R-6] la convención y la skill git-workflow dicen $lengua"
  fi
  if [ "$modo" = completo ]; then
    # La línea que sigue al bloque DECIDED de la convención es en blanco (si no, la regla siguiente se vuelve parte de la cita).
    n=$(grep -nE 'is written in ' "$p/docs/github-naming-convention.md" | head -1 | cut -d: -f1)
    if [ -n "$n" ] && [ -z "$(sed -n "$((n + 1))p" "$p/docs/github-naming-convention.md")" ]; then r=0; else r=1; fi; tap_check $r "[<modo> R-6] después del bloque DECIDED de la convención queda una línea en blanco" "[$modo R-6] después del bloque DECIDED de la convención queda una línea en blanco"
  fi
  ! grep -rq 'the template itself\|la plantilla misma' "$p/AGENTS.md" "$p/docs" "$p/.claude/skills" 2>/dev/null; tap_check $? "[<modo> R-6] el aviso del kit (descripciones en español en este repo) no llega al proyecto" "[$modo R-6] el aviso del kit (descripciones en español en este repo) no llega al proyecto"
done
[ -z "$(cd "$RAIZ" && git grep -l '<COMMIT_LANG>' -- . ':!CHANGELOG.md' ':!docs/decisions/ADR-001-*' ':!scripts/test-*.sh' || :)" ]
tap_check $? "456: no <COMMIT_LANG> marker is left in the kit (projects always write the descriptions in English)"
if grep -q 'template:start' "$RAIZ/AGENTS.md" && grep -qi 'in Spanish' "$RAIZ/AGENTS.md" \
  && grep -qi 'in Spanish' "$RAIZ/docs/github-naming-convention.md" && grep -qi 'in Spanish' "$RAIZ/.claude/skills/git-workflow/SKILL.md"; then r=0; else r=1; fi
tap_check $r "el kit dice, en un bloque template:, que sus commits van en español (AGENTS.md, convención y git-workflow: quien lea solo la skill o la convención también lo sabe)"

# Un docs/*.es.md propio del proyecto no es un error: solo el kit es de un idioma.
p="$TMP/lang-propio"
copiar "$p"
(cd "$p" && ./scripts/init-template.sh Demo >/dev/null 2>&1 && git add -A && git commit -qm init)
tipos=$(python3 -c "import json,sys; print(' '.join(s['type'] for s in json.load(open(sys.argv[1]))['sensitive']))" "$p/docs/agents-map.json"); [[ " $tipos " == *" agents "* ]]; tap_check $? "188: [completo] el mapa instalado trae la categoría sensitive agents" "188: [completo] el mapa instalado trae la categoría sensitive agents (tipos: $tipos)"
cubre=$(python3 -c "
import json, sys
sys.path.insert(0, sys.argv[1] + '/scripts/agents')
from agents_map import coincide
g = [x for s in json.load(open(sys.argv[1] + '/docs/agents-map.json'))['sensitive'] if s['type'] == 'agents' for x in s['paths']]
print(all(coincide(r, g) for r in ('.claude/skills/orchestrate/routing.py', '.claude/agents/implementer.md', 'docs/agents/subagent-contract.md', '.claude/skills/implement-issue/prepare.sh', '.claude/skills/review-pr/SKILL.md', 'scripts/agents/task_events.py', 'AGENTS.md')))
" "$p"); [ "$cubre" = True ]; tap_check $? "188: [completo] la categoría agents del mapa instalado cubre orchestrate, los agentes, el contrato, implement-issue, review-pr, task_events y AGENTS.md" "188: [completo] la categoría agents del mapa instalado cubre orchestrate, los agentes, el contrato, implement-issue, review-pr, task_events y AGENTS.md (salida: $cubre)"
c=0; s=$(trap - ERR; cd "$p" && python3 scripts/agents/check-docs.py 2>&1) || c=$?; tap_status "$c" 1; tap_no_traceback "$s"
! grep -q "agents-map.json: sensitive 'agents'" <<<"$s"; tap_check $? "188: [completo] check-docs del proyecto recién creado no rechaza las rutas de la categoría agents" "188: [completo] check-docs del proyecto recién creado no rechaza las rutas de la categoría agents"
printf '# Guía\n' >"$p/docs/manual.es.md"
c=0; s=$(trap - ERR; cd "$p" && python3 scripts/agents/check-docs.py 2>&1) || c=$?; tap_status "$c" 1; tap_no_traceback "$s"
[ -f "$p/docs/manual.es.md" ] && ! grep -q 'manual' <<<"$s"; tap_check $? "[completo] un docs/manual.es.md propio no hace fallar el CI de docs del proyecto"
for malo in "--lang fr" "--lang" "--lang="; do
  p="$TMP/lang-malo"; rm -rf "$p"; copiar "$p"
  c=0
  # shellcheck disable=SC2086  # $malo se parte a propósito en opción y valor
  s=$(trap - ERR; cd "$p" && ./scripts/init-template.sh Demo $malo 2>&1) || c=$?; tap_status "$c" 1
  [ "$c" -ne 0 ] && grep -q -- '--lang' <<<"$s" && [ -e "$p/scripts/init-template.sh" ]
  tap_check $? "el init rechaza '<malo>' con un mensaje sobre --lang y sin tocar nada" "el init rechaza '$malo' con un mensaje sobre --lang y sin tocar nada"
done

# Los test-*.sh que deja el init pasan en el proyecto nuevo (los corre el CI), con cualquier rama base.
for combinacion in "completo main" "chico main" "completo develop" "chico develop"; do
  read -r modo base <<<"$combinacion"
  p="$TMP/tests-$modo-$base"
  copiar "$p"
  extra=(); [ "$modo" = chico ] && extra=(--small)
  (cd "$p" && ./scripts/init-template.sh Demo "$base" ${extra[@]+"${extra[@]}"} >/dev/null 2>&1 && git add -A && git commit -qm init)
  esperado="[main]"; [ "$base" = develop ] && esperado="[main, develop]"
  for w in docs labels; do
    grep -qxF "    branches: $esperado" "$p/.github/workflows/$w.yml" && ! grep -q 'for the template itself' "$p/.github/workflows/$w.yml"
    tap_check $? "[<modo>, base <base>] <w>.yml corre en los pushes a <esperado>" "[$modo, base $base] $w.yml corre en los pushes a $esperado"
  done
  # Un test del proyecto instalado que falla o se cae corta la corrida: tap_run muestra el final de su salida
  # (las líneas FAIL) en el Bail out!, y una falla que no se repite (#77) se puede investigar con el log del CI.
  # El primer test anidado que falla corta toda la corrida (falla cerrada, ADR-002): el tap_ok de abajo no puede fallar.
  while read -r t; do
    tap_run salida 0 bash "$p/$t"
  done < <(cd "$p" && git ls-files '*test-*.sh')
  tap_ok "[<modo>, base <base>] los test-*.sh del proyecto instalado pasan todos" "[$modo, base $base] los test-*.sh del proyecto instalado pasan todos"
done

# check-docs.py falla si AGENTS.md dice que algo está ignorado y no lo está.
p="$TMP/completo"
c=0; s=$(trap - ERR; cd "$p" && python3 scripts/agents/check-docs.py 2>&1) || c=$?; tap_status "$c" 1; tap_no_traceback "$s"
! grep -q 'is ignored, but' <<<"$s"; tap_check $? "check-docs.py no se queja si lo que AGENTS.md dice ignorado lo está"
# Una frase que dice que algo NO está ignorado no es una afirmación de que lo esté.
cp "$p/AGENTS.md" "$TMP/AGENTS.md"
# shellcheck disable=SC2016  # backticks de Markdown literales
echo '- `dist/` no está ignorado: se commitea.' >>"$p/AGENTS.md"
# shellcheck disable=SC2016  # backticks de Markdown literales
echo '- `build/` is not ignored: it is committed.' >>"$p/AGENTS.md"
c=0; s=$(trap - ERR; cd "$p" && python3 scripts/agents/check-docs.py 2>&1) || c=$?; tap_status "$c" 1; tap_no_traceback "$s"
! grep -q 'dist/\|build/' <<<"$s"; tap_check $? "check-docs.py no se queja de una frase que dice que algo no está ignorado"
cp "$TMP/AGENTS.md" "$p/AGENTS.md"
(cd "$p" && git rm -q .gitignore)
c=0; s=$(trap - ERR; cd "$p" && python3 scripts/agents/check-docs.py 2>&1) || c=$?; tap_status "$c" 1
[ "$c" -ne 0 ] && grep -q 'AGENTS.md.*\.env.*ignored' <<<"$s"; tap_check $? "check-docs.py falla si AGENTS.md dice que .env* está ignorado y no lo está"
# Una línea que afirma una cosa y niega otra: la negación no tapa la afirmación.
grep -Ev 'ignorad|ignored' "$TMP/AGENTS.md" >"$p/AGENTS.md"
# shellcheck disable=SC2016  # backticks de Markdown literales
echo '- `.env*` están ignorados; `dist/` no está ignorado.' >>"$p/AGENTS.md"
c=0; s=$(trap - ERR; cd "$p" && python3 scripts/agents/check-docs.py 2>&1) || c=$?; tap_status "$c" 1; tap_no_traceback "$s"
grep -q 'AGENTS.md.*\.env.*ignored' <<<"$s" && ! grep -q 'dist/' <<<"$s"; tap_check $? "check-docs.py valida la afirmación aunque la misma línea niegue otra cosa"

# La negación se decide por cada patrón, aunque la afirmación y la negación estén en la misma frase.
# Sin .gitignore: tiene que reclamar por .env* y nunca por dist/.
while IFS= read -r frase; do
  grep -Ev 'ignorad|ignored' "$TMP/AGENTS.md" >"$p/AGENTS.md"; printf -- '- %s\n' "$frase" >>"$p/AGENTS.md"
  c=0; s=$(trap - ERR; cd "$p" && python3 scripts/agents/check-docs.py 2>&1) || c=$?; tap_status "$c" 1; tap_no_traceback "$s"
  grep -q 'AGENTS.md.*\.env.*ignored' <<<"$s" && ! grep -q 'dist/' <<<"$s"; tap_check $? "check-docs.py valida .env* en: <frase>" "check-docs.py valida .env* en: $frase"
done <<'FRASES'
`.env*` está ignorado y `dist/` no está ignorado.
`dist/` no está ignorado, `.env*` sí está ignorado.
`.env*` no se commitea porque está ignorado.
`dist/` nunca está ignorado; `.env*` está ignorado.
Están ignorados: `.env*`.
`.env*` is ignored and `dist/` is not ignored.
`dist/` is not ignored, `.env*` is ignored.
`.env*` is never committed because it is ignored.
`dist/` is never ignored; `.env*` is ignored.
`dist/` isn't ignored, `.env*` is ignored.
Ignored: `.env*`.
FRASES

# La línea del flujo elegida en el init (#181): statusLine en .claude/settings.json, registrada para update.py y grow.py.
for modo in completo chico; do
  p="$TMP/flow-$modo"
  copiar "$p"
  extra=(); [ "$modo" = chico ] && extra=(--small)
  (cd "$p" && ./scripts/init-template.sh Demo main ${extra[@]+"${extra[@]}"} --flow-line >/dev/null 2>&1)
  tap_check $? "[<modo>] el init con --flow-line termina bien" "[$modo] el init con --flow-line termina bien"
  python3 - "$p" <<'PY'
import json, sys
p = sys.argv[1]
ajustes = json.load(open(f"{p}/.claude/settings.json"))
assert "scripts/agents/flow.py" in ajustes["statusLine"]["command"], ajustes
assert ajustes["statusLine"]["refreshInterval"] == 1, ajustes
assert ajustes["hooks"]["PreToolUse"], "the guardrails hook stays"
for evento, modo in (("UserPromptSubmit", "on"), ("Stop", "off")):
    assert any(h["command"].endswith("--busy " + modo) for g in ajustes["hooks"][evento] for h in g["hooks"]), evento
assert json.load(open(f"{p}/.agent-kit.json"))["flow_line"] is True
PY
  tap_check $? "[<modo>] --flow-line agrega el statusLine (cada 1 s) y los hooks --busy, conserva el de guardrails y registra flow_line: true" "[$modo] --flow-line agrega el statusLine (cada 1 s) y los hooks --busy, conserva el de guardrails y registra flow_line: true"
  # El comando del statusLine, corrido como lo corre Claude Code: en un proyecto no aparece la marca.
  (cd "$p" && git add -A && git commit -qm init && git checkout -qb claude/7-algo)
  cmd=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['statusLine']['command'])" "$p/.claude/settings.json")
  s=$(cd "$p" && printf '{"workspace":{"current_dir":"%s"}}' "$p" | NO_COLOR=1 PATH="/usr/bin:/bin" sh -c "$cmd" 2>&1)
  grep -q '▸implement' <<<"$s" && grep -q '#7' <<<"$s" && ! grep -q '(● ●)' <<<"$s"
  tap_check $? "[<modo>] el statusLine del proyecto muestra el paso y no la carita de la marca" "[$modo] el statusLine del proyecto muestra el paso y no la carita de la marca"
  # Con otro cwd (Claude Code puede correr el comando desde otro directorio) CLAUDE_PROJECT_DIR lleva al script; sin él, git rev-parse.
  s=$(cd "$TMP" && printf '{"workspace":{"current_dir":"%s"}}' "$p" | NO_COLOR=1 CLAUDE_PROJECT_DIR="$p" PATH="/usr/bin:/bin" sh -c "$cmd" 2>&1)
  grep -q '▸implement' <<<"$s" && grep -q 'CLAUDE_PROJECT_DIR' <<<"$cmd" && grep -q 'rev-parse --show-toplevel' <<<"$cmd"
  tap_check $? "[<modo>] el comando del statusLine prueba CLAUDE_PROJECT_DIR y después git rev-parse" "[$modo] el comando del statusLine prueba CLAUDE_PROJECT_DIR y después git rev-parse"
  # La guía de la línea del flujo nombra a Barrilete solo en bloques brand: el proyecto no los trae, y sus enlaces y anclas siguen sanos.
  python3 - "$p" "$modo" <<'PY'
import glob, subprocess, sys
p, modo = sys.argv[1:3]
guias = glob.glob(f"{p}/docs/guides/flow-line*.md")
assert bool(guias) == (modo == "completo"), "the guide stays in the full project and goes with docs/guides in the small one"
for g in guias:
    t = open(g, encoding="utf-8").read()
    assert "barrilete" not in t.lower() and "brand:" not in t, g
r = subprocess.run([sys.executable, "scripts/agents/check-docs.py"], cwd=p, capture_output=True, text=True)
assert "flow-line" not in r.stdout + r.stderr, r.stdout + r.stderr
PY
  tap_check $? "[<modo>] la guía flow-line del proyecto no menciona a Barrilete y check-docs no marca nada de ella" "[$modo] la guía flow-line del proyecto no menciona a Barrilete y check-docs no marca nada de ella"
done
p="$TMP/no-flow"
copiar "$p"
(cd "$p" && ./scripts/init-template.sh Demo main --no-flow-line >/dev/null 2>&1) && ! grep -q statusLine "$p/.claude/settings.json"
tap_check $? "--no-flow-line se acepta y no agrega el statusLine"

# tiene <texto> <archivo>: falla (con 1) si el archivo no existe; un grep sobre un archivo que falta sería un crash (status 2), no un caso que falla.
tiene() { [ -f "$2" ] && grep -qF -- "$1" "$2"; }
# DDD mínimo (ADR-003, #216): glosario y mapa de contextos en todo proyecto nuevo, completo y chico.
# Completo: docs/reference/{glossary,contexts}.md; chico: docs/{glossary,contexts}.md. Los dos enlazados desde sus índices.
for modo in completo chico; do
  p="$TMP/ddd-$modo"
  copiar "$p"
  extra=(); [ "$modo" = chico ] && extra=(--small)
  (cd "$p" && ./scripts/init-template.sh Demo main ${extra[@]+"${extra[@]}"} >/dev/null 2>&1); tap_check $? "[<modo> ddd] el init termina bien" "[$modo ddd] el init termina bien"
  if [ "$modo" = completo ]; then d="$p/docs/reference"; ref=reference/; else d="$p/docs"; ref=""; fi
  [ -f "$d/glossary.md" ] && [ -f "$d/contexts.md" ]; tap_check $? "[<modo> ddd] el proyecto trae el glosario y el mapa de contextos en su ruta" "[$modo ddd] el proyecto trae el glosario y el mapa de contextos en su ruta"
  tiene "(${ref}glossary.md)" "$p/docs/README.md"; tap_check $? "[<modo> ddd] docs/README.md enlaza el glosario" "[$modo ddd] docs/README.md enlaza el glosario"
  tiene "(${ref}contexts.md)" "$p/docs/README.md"; tap_check $? "[<modo> ddd] docs/README.md enlaza los contextos" "[$modo ddd] docs/README.md enlaza los contextos"
  tiene "(${ref}glossary.md)" "$p/docs/llms.txt"; tap_check $? "[<modo> ddd] docs/llms.txt enlaza el glosario" "[$modo ddd] docs/llms.txt enlaza el glosario"
  tiene "(${ref}contexts.md)" "$p/docs/llms.txt"; tap_check $? "[<modo> ddd] docs/llms.txt enlaza los contextos" "[$modo ddd] docs/llms.txt enlaza los contextos"
  gl_c='| Term | Definition | Name in the code'; gl_k='| Context |'; ct_c='| Context | Responsibility | Own terms | Depends on | Code paths |'; rel='## How they relate'
  tiene "$gl_c" "$d/glossary.md"; tap_check $? "[<modo> ddd] el glosario es una tabla (término, definición, nombre en el código) en inglés" "[$modo ddd] el glosario es una tabla (término, definición, nombre en el código) en inglés"
  if [ "$modo" = completo ]; then
    tiene "$gl_c $gl_k" "$d/glossary.md"; tap_check $? "[completo ddd] el glosario completo tiene la columna de contexto en inglés" "[completo ddd] el glosario completo tiene la columna de contexto en inglés"
    tiene "ADR-003 D7" "$p/docs/llms.txt"; tap_check $? "[completo ddd] la regla de llms.txt exceptúa el glosario y los contextos (ADR-003 D7)" "[completo ddd] la regla de llms.txt exceptúa el glosario y los contextos (ADR-003 D7)"
    tiene "$rel" "$d/contexts.md"; tap_check $? "[completo ddd] contexts.md tiene la sección de cómo se relacionan los contextos" "[completo ddd] contexts.md tiene la sección de cómo se relacionan los contextos"
    tiene "(contexts.md)" "$d/README.md"; tap_check $? "[completo ddd] docs/reference/README.md enlaza los contextos" "[completo ddd] docs/reference/README.md enlaza los contextos"
    tiene "(glossary.md)" "$d/README.md"; tap_check $? "[completo ddd] docs/reference/README.md enlaza el glosario" "[completo ddd] docs/reference/README.md enlaza el glosario"
    tiene '"contexts": []' "$p/docs/agents-map.json"; tap_check $? "[completo ddd] el mapa trae la sección contexts vacía" "[completo ddd] el mapa trae la sección contexts vacía"
    k=$(mapa_lista "$p/docs/agents-map.json" required docs/reference/contexts.md); [ "$k" = True ]; tap_check $? "[completo ddd] el mapa pide contexts.md en required" "[completo ddd] el mapa pide contexts.md en required"
    k=$(mapa_lista "$p/docs/agents-map.json" review docs/reference/contexts.md); [ "$k" = True ]; tap_check $? "[completo ddd] el mapa pide revisar contexts.md cuando cambia el mapa" "[completo ddd] el mapa pide revisar contexts.md cuando cambia el mapa"
    k=$(mapa_lista "$p/docs/agents-map.json" required docs/reference/glossary.md); [ "$k" = True ]; tap_check $? "[completo ddd] el mapa pide el glosario en required" "[completo ddd] el mapa pide el glosario en required"
    tiene 'depends_on' "$p/docs/agents-map.json"; tap_check $? "[completo ddd] el _help del mapa explica la sección contexts (name, paths, depends_on)" "[completo ddd] el _help del mapa explica la sección contexts (name, paths, depends_on)"
  else
    tiene "$ct_c" "$d/contexts.md"; tap_check $? "[chico ddd] contexts.md del chico es una tabla con la columna de rutas de código" "[chico ddd] contexts.md del chico es una tabla con la columna de rutas de código"
    k=$(claves_mapa "$p/docs/agents-map.json"); [ "$k" = "['red']" ]; tap_check $? "[chico ddd] el mapa del chico sigue con solo la sección red" "[chico ddd] el mapa del chico sigue con solo la sección red"
  fi
done

tap_done
