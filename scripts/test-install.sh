#!/usr/bin/env bash
# shellcheck disable=SC2319  # "<condition>; tap_check $?" is the pattern of the tests (tap.sh)
# Tests de install.py de punta a punta: un repo existente con todos los choques (README, AGENTS.md,
# CLAUDE.md, settings.json con hooks propios, docs.yml propio, labels propios con un `gh` falso,
# .md con links rotos, .sh que no pasa shellcheck) y una plantilla local con dos versiones.
# Uso: bash scripts/test-install.sh
# shellcheck disable=SC2016  # los fixtures llevan $1 y backticks literales
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/test-install-XXXXXX")" && pwd -P)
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
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=t@t
# Ningún git de la prueba corre gc ni mantenimiento en segundo plano (#190, #186, #224): ver scripts/agents/git-quiet.sh.
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/git-quiet.sh"
# Lo que GIT_CONFIG_* (y GIT_CONFIG_PARAMETERS, de git -c) traiga el entorno de quien corre el test no entra a sus repos (decisión de la persona en #238: https://github.com/lautioliver/barrilete-kit/pull/238#issuecomment-6618762051); el helper no pisa GIT_CONFIG_COUNT ni sus KEY/VALUE, así que se limpian acá (GIT_CONFIG_PARAMETERS ya lo limpia el helper desde #239).
# shellcheck disable=SC2046
unset GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS $(compgen -v | grep -E '^GIT_CONFIG_(KEY|VALUE)_' || :)
git_quiet_env
unset BASE AGENT_KIT_TEMPLATE
cfg=$(git -C "$TMP" config --list 2>/dev/null)
grep -qxF gc.auto=0 <<<"$cfg"; tap_check $? "los git de la prueba no corren gc automático"
grep -qxF maintenance.auto=false <<<"$cfg"; tap_check $? "los git de la prueba no corren mantenimiento automático"

# La plantilla tal como está en el árbol, con una versión etiquetada (v0.1.0).
P="$TMP/plantilla"
mkdir -p "$P"
(cd "$RAIZ" && git ls-files -z -co --exclude-standard | tar --null -T - -cf -) | (cd "$P" && tar -xf -)
(cd "$P" && git init -q -b main && echo 0.1.0 >VERSION && git add -A && git commit -qm v0.1.0 && git tag v0.1.0) >/dev/null 2>&1

# `gh` falso: solo `gh label list`, con los labels de $TMP/labels.json (o falla si no existe).
mkdir -p "$TMP/bin"
cat >"$TMP/bin/gh" <<'SH'
#!/usr/bin/env bash
[ "$1 $2" = "label list" ] && [ -f "$FAKE_LABELS" ] && { cat "$FAKE_LABELS"; exit 0; }
echo "gh: not logged in" >&2; exit 1
SH
chmod +x "$TMP/bin/gh"
export FAKE_LABELS="$TMP/labels.json"
cat >"$FAKE_LABELS" <<'JSON'
[
  {"name": "bug", "color": "d73a4a", "description": "Something isn't working"},
  {"name": "mi-label", "color": "00ff00", "description": "propio del proyecto"},
  {"name": "TYPE:Bug", "color": "123456", "description": "mayúsculas distintas"}
]
JSON

# Repo existente con todos los choques.
repo() { # repo <dir>
  local u=$1
  mkdir -p "$u" && cd "$u" || return 1
  git init -q -b main
  printf '# Mi app\n' >README.md
  printf 'MIT mía\n' >LICENSE
  printf 'node_modules\n.env\n' >.gitignore
  printf '# Reglas de mi app\n\nusar tabs\n' >AGENTS.md
  printf '# Claude de mi app\n\nregla propia\n' >CLAUDE.md
  mkdir -p .claude .github/workflows .github/ISSUE_TEMPLATE docs notas src
  cat >.claude/settings.json <<'JSON'
{
  "hooks": {
    "PreToolUse": [
      {"matcher": "Bash", "hooks": [{"type": "command", "command": "echo mi-hook"}]}
    ],
    "PostToolUse": [
      {"matcher": "Edit", "hooks": [{"type": "command", "command": "echo post"}]}
    ]
  },
  "model": "sonnet"
}
JSON
  printf 'name: CI propio\non: push\njobs: {}\n' >.github/workflows/docs.yml
  printf 'name: Otro\non: push\njobs: {}\n' >.github/workflows/ci.yml
  printf 'mi plantilla de PR\n' >.github/pull_request_template.md
  printf 'blank_issues_enabled: true\n' >.github/ISSUE_TEMPLATE/config.yml
  printf '# Docs de mi app\n' >docs/README.md
  printf '# Guía\n\n[roto](nada.md)\n' >docs/guia.md
  mkdir -p docs/decisions && printf '# ADR-001 propio\n' >docs/decisions/ADR-001-mio.md
  printf '# Roto\n\n[no existe](nada.md)\n' >notas/roto.md
  printf '# Notas\n\n[tampoco](../otra.md) y `src/falta.sh`\n' >NOTAS.md
  printf '#!/bin/bash\nrm $1\n' >src/borrar.sh
  printf '#!/bin/bash\necho "falla a propósito"; exit 1\n' >src/test-propio.sh
  git add -A && git commit -qm "repo existente"
}
U="$TMP/usuario"
(repo "$U") >/dev/null 2>&1
HEAD0=$(git -C "$U" rev-parse HEAD)
instalar() { (cd "$U" && PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" "$@" 2>&1); }

# --- Rechazos: no escriben nada. ---
echo sucio >>"$U/README.md"
c=0; s=$(trap - ERR; instalar Demo main --template "$P") || c=$?; tap_status "$c" 1
[ "$c" -ne 0 ] && grep -qi "uncommitted" <<<"$s" && ! [ -e "$U/.agent-kit.json" ]
tap_check $? "no instala con cambios sin commitear"
git -C "$U" checkout -q README.md

c=0; s=$(trap - ERR; instalar Demo main --template "$P" --opcion-rara) || c=$?; tap_status "$c" 1
[ "$c" -ne 0 ] && grep -qi "unknown option" <<<"$s" && es -z "$(git -C "$U" status --porcelain)"
tap_check $? "una opción desconocida falla (para pasarle opciones al init va después de --)"

mv "$FAKE_LABELS" "$FAKE_LABELS.off"
c=0; s=$(trap - ERR; instalar Demo main --template "$P") || c=$?; tap_status "$c" 1
[ "$c" -ne 0 ] && grep -qi "label" <<<"$s" && es -z "$(git -C "$U" status --porcelain)"
tap_check $? "si no puede leer los labels del repo (gh falla) no instala: el sync los borraría"
mv "$FAKE_LABELS.off" "$FAKE_LABELS"

# --- --draft: muestra el plan y no escribe. ---
cd "$U" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P" --draft
c=$TAP_RC
cd "$TMP" || exit 1
es "$c" -eq 0 && es -z "$(git -C "$U" status --porcelain)" && ! [ -e "$U/.agent-kit" ] && ! [ -e "$U/.agent-kit.json" ]
tap_check $? "--draft no escribe nada"
grep -q 'barrilete-docs.yml' <<<"$s" && grep -q 'AGENTS.md' <<<"$s"
tap_check $? "--draft muestra el plan (el workflow renombrado y lo que queda pendiente)"

# --- Instalación. ---
cd "$U" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
c=$TAP_RC
cd "$TMP" || exit 1
es "$c" -eq 0; tap_check $? "instala en un repo existente" "instala en un repo existente (salida: $(tail -1 <<<"$s"))"
es "$(git -C "$U" rev-parse HEAD)" = "$HEAD0"; tap_check $? "no commitea"
! [ -e "$U/.claude/skills/implement-issue/corpus" ] && ! [ -e "$U/.agent-kit/pending/.claude/skills/implement-issue/corpus" ]; tap_check $? "no instala el corpus de red.sh (son fixtures del kit)"
es "$(cat "$U/README.md")" = "# Mi app" && es "$(cat "$U/LICENSE")" = "MIT mía"
tap_check $? "README y LICENSE quedan como estaban"
es "$(cat "$U/AGENTS.md")" = "$(printf '# Reglas de mi app\n\nusar tabs')"; tap_check $? "AGENTS.md del proyecto no se toca"
for f in AGENTS.md docs/README.md .github/pull_request_template.md .github/ISSUE_TEMPLATE/config.yml; do
  es -f "$U/.agent-kit/pending/$f" && ! cmp -s "$U/$f" "$U/.agent-kit/pending/$f"
  tap_check $? "la versión del kit de <f> queda en .agent-kit/pending/ y la del proyecto no se toca" "la versión del kit de $f queda en .agent-kit/pending/ y la del proyecto no se toca"
done
grep -q 'blank_issues_enabled: true' "$U/.github/ISSUE_TEMPLATE/config.yml" && grep -q 'mi plantilla de PR' "$U/.github/pull_request_template.md"
tap_check $? "la plantilla de PR y config.yml del proyecto siguen siendo las suyas"
grep -q 'AGENTS.md' <<<"$s" && grep -q '.agent-kit/pending' <<<"$s"
tap_check $? "el resumen dice qué quedó pendiente de integrar"

grep -qi 'just before merging' <<<"$s" && grep -q 'labels.py' <<<"$s"
tap_check $? "el resumen dice que hay que volver a correr labels.py justo antes de mergear (los labels creados en el medio)"

# .gitignore y CLAUDE.md.
es "$(grep -cxF '.env' "$U/.gitignore")" = 1 && grep -qxF 'node_modules' "$U/.gitignore" \
  && grep -qxF '# barrilete' "$U/.gitignore" && grep -qxF '.agent-kit/' "$U/.gitignore" && grep -qxF '__pycache__' "$U/.gitignore"
tap_check $? ".gitignore conserva lo suyo y agrega solo lo que falta en un bloque # barrilete"
# #324: el store de aprendizaje (ADR-007 D2) llega al proyecto: su directorio ignorado y learning.json en local.
grep -qxF '.barrilete/learning/' "$U/.gitignore"; tap_check $? "324: el bloque # barrilete del .gitignore trae .barrilete/learning/"
[ "$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])) == {"store": "local"})' "$U/.barrilete/learning.json" 2>&1 || :)" = True ]
tap_check $? "324: la instalación trae .barrilete/learning.json con store local"
grep -q 'regla propia' "$U/CLAUDE.md" && grep -qx '@AGENTS.md' "$U/CLAUDE.md"
tap_check $? "CLAUDE.md conserva lo suyo y agrega @AGENTS.md"

# settings.json: fusión JSON.
python3 - "$U/.claude/settings.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
pre = s["hooks"]["PreToolUse"]
cmds = [h["command"] for g in pre for h in g["hooks"]]
assert "echo mi-hook" in cmds, cmds
assert sum("guardrails.py" in c for c in cmds) == 1, cmds
assert s["hooks"]["PostToolUse"][0]["hooks"][0]["command"] == "echo post"
assert s["model"] == "sonnet"
PY
tap_check $? "settings.json conserva sus hooks y su configuración, y agrega el hook de guardrails una vez"
! grep -q statusLine "$U/.claude/settings.json"; tap_check $? "sin -- --flow-line no se agrega el statusLine de la línea del flujo"

# Workflows.
grep -q 'CI propio' "$U/.github/workflows/docs.yml" && grep -q 'Docs' "$U/.github/workflows/barrilete-docs.yml" \
  && es -f "$U/.github/workflows/ci.yml"
tap_check $? "el docs.yml propio no se pisa: el del kit va como barrilete-docs.yml"
es -f "$U/.github/workflows/labels.yml" && ! [ -e "$U/.github/workflows/barrilete-labels.yml" ]
tap_check $? "un workflow que no choca conserva su nombre"

# Labels.
python3 - "$U/.github/labels.yml" <<'PY'
import re, sys
nombres = re.findall(r'^- name:\s*"?(.*?)"?\s*$', open(sys.argv[1], encoding="utf-8").read(), re.M)
bajos = [n.lower() for n in nombres]
assert len(bajos) == len(set(bajos)), "repetidos: %s" % nombres
assert "mi-label" in nombres and "bug" in nombres and "type:bug" in bajos, nombres
PY
tap_check $? "labels.yml = labels del kit + los del repo, sin repetir (ni por mayúsculas)"
grep -q 'mi-label' <<<"$s" && grep -qi 'github default\|default' <<<"$s"
tap_check $? "el resumen cuenta los labels del repo que conservó (y avisa de los por defecto de GitHub)"

# .agent-kit.json: solo lo del kit.
python3 - "$U" <<'PY'
import json, sys
u = sys.argv[1]
k = json.load(open(u + "/.agent-kit.json"))
f = k["files"]
for propio in ("README.md", "LICENSE", "NOTAS.md", "notas/roto.md", "src/borrar.sh", "src/test-propio.sh",
               "AGENTS.md", "CLAUDE.md", ".gitignore", ".claude/settings.json", ".github/workflows/docs.yml",
               ".github/workflows/ci.yml", "docs/README.md", ".github/pull_request_template.md",
               ".github/labels.yml"):
    assert propio not in f, propio + " no es del kit"
for kit in (".github/workflows/barrilete-docs.yml", ".claude/skills/debug/SKILL.md", "scripts/agents/check-docs.py"):
    assert kit in f, kit
assert k["project"] == "Demo" and k["base_branch"] == "main" and k["version"] == "0.1.0", k
assert k["renames"] == {".github/workflows/docs.yml": ".github/workflows/barrilete-docs.yml"}, k.get("renames")
PY
tap_check $? ".agent-kit.json tiene solo los archivos del kit, con los renombres"
! [ -e "$U/scripts/install.py" ] && ! [ -e "$U/scripts/test-install.sh" ] && ! [ -e "$U/scripts/init-template.sh" ]
tap_check $? "no instala el instalador ni el init (son de la plantilla)"

# El CI del kit pasa con el código del usuario (con lo instalado ya commiteado: los scripts miran `git ls-files`).
(cd "$U" \
  && git add -A && git commit -qm "instala barrilete") >/dev/null 2>&1
c=0; s2=$(trap - ERR; cd "$U" && python3 scripts/agents/check-docs.py 2>&1) || c=$?; tap_status "$c" 1; tap_no_traceback "$s2"
# Con el mapa de ejemplo (TODO) el check falla a propósito hasta que el proyecto lo completa: lo que no
# puede fallar son los .md del usuario, ni las rutas del kit que acaba de instalar.
! grep -q 'roto.md\|NOTAS.md\|guia.md\|ADR-001-mio' <<<"$s2" && ! grep -q 'Traceback\|matches no file\|broken link\|missing path' <<<"$s2"
tap_check $? "en un repo instalado check-docs.py no revisa los .md del usuario (NOTAS.md, docs/guia.md) y no marca rutas ni links rotos del kit"
[[ "$s2" != *glossary* && "$s2" != *contexts.md* ]]
tap_check $? "en un repo instalado check-docs.py no exige el glosario ni el mapa de contextos ni sus enlaces (los índices son del proyecto)" "en un repo instalado check-docs.py no exige el glosario ni el mapa de contextos ni sus enlaces (salida: $s2)"
lista=$(cd "$U" && python3 scripts/agents/check-docs.py --list '*.sh')
! grep -q '^src/' <<<"$lista" && grep -q 'scripts/agents/test-base.sh' <<<"$lista"
tap_check $? "la lista de scripts del CI no incluye los .sh del usuario"
lista=$(cd "$U" && python3 scripts/agents/check-docs.py --list '*test-*.sh')
! grep -q 'src/test-propio.sh' <<<"$lista"; tap_check $? "el CI no corre los test-*.sh del usuario"
c=0; (trap - ERR; cd "$U" && python3 scripts/agents/check-docs.py --list '*.sh' | xargs shellcheck) >/dev/null 2>&1 || c=$?; tap_status "$c" 0
es "$c" -eq 0; tap_check $? "shellcheck pasa sobre los scripts del kit instalados"

# Reinstalar: se frena (ya hay .agent-kit.json).
c=0; s=$(trap - ERR; instalar Demo main --template "$P") || c=$?; tap_status "$c" 1
[ "$c" -ne 0 ] && grep -q 'update.py' <<<"$s"; tap_check $? "en un repo ya instalado falla y apunta a update.py"

# update.py después de instalar: respeta los renombres y no pisa lo del usuario.
(
  cd "$P" && echo 0.2.0 >VERSION && echo "# cambio de la plantilla v0.2" >>.github/workflows/docs.yml \
    && echo "Línea nueva v0.2." >>.claude/skills/debug/SKILL.md && git add -A && git commit -qm v0.2.0 && git tag v0.2.0
) >/dev/null 2>&1
rm -rf "$U/.agent-kit/pending"
c=0; s=$(trap - ERR; cd "$U" && python3 scripts/update.py --template "$P" 2>&1) || c=$?; tap_status "$c" 0
es "$c" -eq 0; tap_check $? "update.py funciona después de instalar" "update.py funciona después de instalar (salida: $(tail -1 <<<"$s"))"
grep -q 'cambio de la plantilla v0.2' "$U/.github/workflows/barrilete-docs.yml" && grep -q 'CI propio' "$U/.github/workflows/docs.yml" \
  && ! grep -q 'cambio de la plantilla' "$U/.github/workflows/docs.yml"
tap_check $? "update.py actualiza barrilete-docs.yml y no toca el docs.yml del usuario"
grep -q 'Línea nueva v0.2.' "$U/.claude/skills/debug/SKILL.md" && es "$(head -1 "$U/AGENTS.md")" = "# Reglas de mi app"
tap_check $? "update.py trae lo nuevo del kit y deja el AGENTS.md del usuario"

# Opciones para el init, después de --: se las pasa sin conocerlas (--small).
# Una plantilla sin tags (el instalador usa la rama por defecto): no hay base para update.py, así que no registra versión.
P2="$TMP/plantilla-sin-tags"
git clone -q --no-tags "$P" "$P2" >/dev/null 2>&1
U2="$TMP/usuario-chico"
(repo "$U2") >/dev/null 2>&1
cd "$U2" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P2" -- --small
c=$TAP_RC
cd "$TMP" || exit 1
es "$c" -eq 0 && grep -q '"mode": "small"' "$U2/.agent-kit.json"
tap_check $? "lo que va después de -- llega al init (--small deja mode small)"
grep -q '"version": null' "$U2/.agent-kit.json"
tap_check $? "instalado desde la rama por defecto (sin tag) no registra una versión que no es la suya"
# grow.py también aplica los renombres: no deja el docs.yml del kit en pending ni toca el del usuario.
(cd "$U2" && rm -rf .agent-kit/pending && git add -A && git commit -qm "instala barrilete chico") >/dev/null 2>&1
c=0; s=$(trap - ERR; cd "$U2" && python3 scripts/grow.py --template "$P2" 2>&1) || c=$?; tap_status "$c" 0
es "$c" -eq 0 && ! [ -e "$U2/.agent-kit/pending/.github/workflows/docs.yml" ] && grep -q 'CI propio' "$U2/.github/workflows/docs.yml"
tap_check $? "grow.py respeta los renombres del instalador (el docs.yml del kit no va a pending)"
c=0; s=$(trap - ERR; cd "$U2" && PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P" -- --nada 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0; tap_check $? "una opción que el init rechaza hace fallar la instalación"

# Casos borde (revisión): un archivo donde el kit espera una carpeta, un workflow con la otra extensión,
# un labels.yml propio, un hook de barandas que ya está con otro comando, y la rama base inválida.
U3="$TMP/usuario-borde"
(
  repo "$U3" && printf 'no soy una carpeta\n' >scripts-ejemplo && mv scripts-ejemplo scripts
  cat >.claude/settings.json <<'JSON'
{"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "python3 scripts/agents/guardrails.py", "timeout": 5}]}]}}
JSON
  printf 'name: Labels propio\non: push\njobs: {}\n' >.github/workflows/unblock.yaml
  mkdir -p .github && printf -- '- name: "solo-mio"\n  color: "ABCDEF"\n  description: ""\n' >.github/labels.yml
  git add -A && git commit -qm borde
) >/dev/null 2>&1
cd "$U3" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
c=$TAP_RC
cd "$TMP" || exit 1
es "$c" -eq 0 && es -f "$U3/.agent-kit.json"; tap_check $? "[borde] un archivo donde el kit espera una carpeta no deja la instalación a medias" "[borde] un archivo donde el kit espera una carpeta no deja la instalación a medias (salida: $(tail -1 <<<"$s"))"
es "$(cat "$U3/scripts")" = "no soy una carpeta" && es -f "$U3/.agent-kit/pending/scripts/update.py"
tap_check $? "[borde] lo que no cabe queda en .agent-kit/pending/ y el archivo del proyecto no se toca"
es -f "$U3/.github/workflows/barrilete-unblock.yml" && es -f "$U3/.github/workflows/unblock.yaml" && ! [ -e "$U3/.github/workflows/unblock.yml" ]
tap_check $? "[borde] un workflow con la otra extensión (.yaml) cuenta como el mismo nombre"
es "$(grep -c 'solo-mio' "$U3/.github/labels.yml")" = 1 && grep -q 'mi-label' "$U3/.agent-kit/pending/.github/labels.yml" \
  && grep -q 'labels.yml' <<<"$s" && grep -qi 'before the first sync' <<<"$s"
tap_check $? "[borde] con un labels.yml propio, el combinado queda en pending y el resumen avisa que hay que integrarlo antes del primer sync"
es "$(grep -c 'guardrails.py' "$U3/.claude/settings.json")" = 1
tap_check $? "[borde] el hook de barandas que ya estaba (con otro comando) no se duplica"
! [ -e "$U3/.github/workflows/labels.yml" ] && ! [ -e "$U3/.github/workflows/barrilete-labels.yml" ] \
  && es -f "$U3/.agent-kit/pending/.github/workflows/labels.yml" && grep -qi 'not installed' <<<"$s"
tap_check $? "[borde] con un labels.yml propio el workflow de sync (delete-other-labels) no se instala activo: va a pending y el resumen lo explica"
# LICENSE: un proyecto sin LICENSE no recibe la del kit en el siguiente update.
U5="$TMP/usuario-sin-licencia"
(repo "$U5" && git rm -q LICENSE && git commit -qm "sin licencia") >/dev/null 2>&1
cd "$U5" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
c=$TAP_RC
cd "$TMP" || exit 1
(cd "$U5" && rm -rf .agent-kit/pending && git add -A && git commit -qm instala) >/dev/null 2>&1
(cd "$P" && echo 0.3.0 >VERSION && echo "# v0.3" >>.claude/skills/debug/SKILL.md && git add -A && git commit -qm v0.3.0 && git tag v0.3.0) >/dev/null 2>&1
s=$(cd "$U5" && python3 scripts/update.py --template "$P" 2>&1); c2=$?
es "$c" -eq 0 && es "$c2" -eq 0 && ! [ -e "$U5/LICENSE" ]
tap_check $? "update.py no agrega el LICENSE del kit a un proyecto instalado que no lo tenía"
# CLAUDE.md como symlink a AGENTS.md: no se escribe a través del link.
U6="$TMP/usuario-symlink"
(repo "$U6" && rm CLAUDE.md && ln -s AGENTS.md CLAUDE.md && git add -A && git commit -qm link) >/dev/null 2>&1
cd "$U6" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
c=$TAP_RC
cd "$TMP" || exit 1
es "$c" -eq 0 && [ -L "$U6/CLAUDE.md" ] && ! grep -q '@AGENTS.md' "$U6/AGENTS.md" && grep -qi 'symlink' <<<"$s"
tap_check $? "CLAUDE.md symlink: no se escribe a través del link y el resumen lo avisa"
# .github es un archivo: la instalación no queda a medias (también para labels.yml).
U7="$TMP/usuario-github-archivo"
(mkdir -p "$U7" && cd "$U7" && git init -q -b main && echo x >.github && echo hi >a.txt && git add -A && git commit -qm x) >/dev/null 2>&1
cd "$U7" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
c=$TAP_RC
cd "$TMP" || exit 1
es "$c" -eq 0 && es -f "$U7/.agent-kit.json" && es "$(cat "$U7/.github")" = x
tap_check $? "[borde] .github como archivo no deja la instalación a medias" "[borde] .github como archivo no deja la instalación a medias (salida: $(tail -1 <<<"$s"))"
U4="$TMP/usuario-base"
(repo "$U4") >/dev/null 2>&1
c=0; s=$(trap - ERR; cd "$U4" && PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo releases --template "$P" 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0 && grep -qi "base branch" <<<"$s" && es -z "$(git -C "$U4" status --porcelain)"
tap_check $? "[borde] una rama base que no es main ni develop falla antes de tocar nada"
c=0; s=$(trap - ERR; cd "$U4" && PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "--upload-pack=touch $TMP/inyectado" 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0 && ! [ -e "$TMP/inyectado" ]; tap_check $? "[borde] un --template que empieza con - no se toma como opción de git"

# .gitignore con una negación del proyecto: el bloque no la anula.
U8="$TMP/usuario-gitignore"
(mkdir -p "$U8" && cd "$U8" && git init -q -b main && printf '.env*\n!.env.example\n' >.gitignore && echo hi >a.txt && git add -A && git commit -qm x) >/dev/null 2>&1
cd "$U8" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
c=$TAP_RC
cd "$TMP" || exit 1
es "$c" -eq 0 && ! (cd "$U8" && git check-ignore -q .env.example) && (cd "$U8" && git check-ignore -q .env)
tap_check $? ".gitignore: el bloque # barrilete no anula el !.env.example del proyecto (y .env sigue ignorado)"

# Lo que el instalador deja afuera a propósito no vuelve con update.py ni grow.py, y desde qué commit se instaló
# manda: no se baja a un tag más viejo. Plantilla con un tag viejo (sin instalador) y HEAD más nuevo.
P5="$TMP/plantilla-vieja"
mkdir -p "$P5"
(cd "$P" && git archive v0.1.0 | tar -xf - -C "$P5") >/dev/null 2>&1
(
  cd "$P5" && rm -f scripts/install.py scripts/test-install.sh && git init -q -b main && echo 0.9.9 >VERSION \
    && git add -A && git commit -qm viejo && git tag v0.9.9 \
    && (cd "$P" && git archive v0.2.0 | tar -xf - -C "$P5") && echo 0.9.9 >VERSION && git add -A && git commit -qm "con instalador"
) >/dev/null 2>&1
SHA2=$(git -C "$P5" rev-parse HEAD)
conlabels() { # conlabels <dir>: repo existente con un labels.yml propio
  (repo "$1" && printf -- '- name: "solo-mio"\n  color: "ABCDEF"\n  description: ""\n' >.github/labels.yml && git add -A && git commit -qm labels) >/dev/null 2>&1
}
U9="$TMP/usuario-ref"; conlabels "$U9"
U10="$TMP/usuario-ref-chico"; conlabels "$U10"
cd "$U9" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P5"
c=$TAP_RC
cd "$TMP" || exit 1
es "$c" -eq 0 && python3 - "$U9" "$SHA2" <<'PY'
import json, sys
k = json.load(open(sys.argv[1] + "/.agent-kit.json"))
assert k["ref"] == sys.argv[2] and k["version"] is None, k
assert ".github/workflows/labels.yml" in k["withheld"], k.get("withheld")
PY
tap_check $? "el instalador registra el commit (ref) y lo que dejó afuera a propósito (withheld)"
grep -q 'withheld\|not installed' <<<"$s"; tap_check $? "el resumen nombra lo que dejó afuera a propósito"
(cd "$U9" && rm -rf .agent-kit/pending && git add -A && git commit -qm instala) >/dev/null 2>&1
cd "$U10" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P5" -- --small
es "$TAP_RC" -eq 0; tap_check $? "la instalación de preparación de usuario-ref-chico sale con 0"
cd "$TMP" || exit 1
(cd "$U10" && rm -rf .agent-kit/pending && git add -A && git commit -qm instala) >/dev/null 2>&1
c=0; s=$(trap - ERR; cd "$U9" && python3 scripts/update.py --template "$P5" 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0 && grep -qi 'does not contain' <<<"$s" && es -z "$(git -C "$U9" status --porcelain)"
tap_check $? "update.py no baja a un tag más viejo que el commit instalado (mensaje claro, no toca nada)"
(
  cd "$P5" && echo 1.0.0 >VERSION && echo "# v1" >>.claude/skills/debug/SKILL.md && git add -A && git commit -qm v1 && git tag v1.0.0
) >/dev/null 2>&1
SHA3=$(git -C "$P5" rev-parse HEAD)
c=0; s=$(trap - ERR; cd "$U9" && python3 scripts/update.py --template "$P5" 2>&1) || c=$?; tap_status "$c" 0
es "$c" -eq 0 && grep -q '# v1' "$U9/.claude/skills/debug/SKILL.md" && es -f "$U9/scripts/agents/labels.py" \
  && grep -q "\"ref\": \"$SHA3\"" "$U9/.agent-kit.json"
tap_check $? "update.py desde un tag que contiene el commit instalado actualiza sin borrar nada y registra el commit nuevo" "update.py desde un tag que contiene el commit instalado actualiza sin borrar nada y registra el commit nuevo (salida: $(tail -1 <<<"$s"))"
! [ -e "$U9/.github/workflows/labels.yml" ] && grep -q 'workflows/labels.yml' <<<"$s"
tap_check $? "update.py no instala el workflow de labels que el instalador dejó afuera, y lo nombra"
c=0; s=$(trap - ERR; cd "$U10" && python3 scripts/grow.py --template "$P5" 2>&1) || c=$?; tap_status "$c" 0
es "$c" -eq 0 && ! [ -e "$U10/.github/workflows/labels.yml" ]
tap_check $? "grow.py no instala el workflow de labels que el instalador dejó afuera"
python3 - "$U10" "$SHA3" <<'PY'
import json, sys
k = json.load(open(sys.argv[1] + "/.agent-kit.json"))
assert k["ref"] == sys.argv[2] and k["version"] == "1.0.0", k
assert ".github/workflows/labels.yml" in k["withheld"], k.get("withheld")
PY
tap_check $? "grow.py registra el commit clonado como ref con la versión de su tag (v1.0.0), y conserva withheld"

# grow.py trae los archivos del HEAD de la plantilla (C), que va por delante del último tag (B): el registro
# tiene que quedar en C, no en el commit de la instalación (A). Si no, update.py baja lo que trajo grow.py a B.
P6="$TMP/plantilla-grow"
mkdir -p "$P6"
(cd "$P" && git archive v0.1.0 | tar -xf - -C "$P6") >/dev/null 2>&1
(cd "$P6" && git init -q -b main && git add -A && git commit -qm A) >/dev/null 2>&1
U12="$TMP/usuario-grow-ref"; (repo "$U12") >/dev/null 2>&1
cd "$U12" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P6" -- --small
es "$TAP_RC" -eq 0; tap_check $? "la instalación de preparación de usuario-grow-ref sale con 0"
cd "$TMP" || exit 1
(cd "$U12" && rm -rf .agent-kit/pending && git add -A && git commit -qm instala) >/dev/null 2>&1
(
  cd "$P6" && echo 1.0.0 >VERSION && echo "# B" >>.claude/skills/debug/SKILL.md && git add -A && git commit -qm B && git tag v1.0.0 \
    && echo "# C" >>.claude/skills/debug/SKILL.md && echo "echo c" >scripts/nuevo-c.sh && git add -A && git commit -qm C
) >/dev/null 2>&1
SHAC=$(git -C "$P6" rev-parse HEAD)
c=0; s=$(trap - ERR; cd "$U12" && python3 scripts/grow.py --template "$P6" 2>&1) || c=$?; tap_status "$c" 0
es "$c" -eq 0 && python3 - "$U12" "$SHAC" <<'PY'
import json, sys
k = json.load(open(sys.argv[1] + "/.agent-kit.json"))
assert k["ref"] == sys.argv[2] and k["version"] is None, k
PY
tap_check $? "grow.py registra el commit desde el que trajo los archivos (C) como ref, con version null" "grow.py registra el commit desde el que trajo los archivos (C) como ref, con version null (salida: $(tail -1 <<<"$s"))"
(cd "$U12" && rm -rf .agent-kit/pending && git add -A && git commit -qm grow) >/dev/null 2>&1
c=0; s=$(trap - ERR; cd "$U12" && python3 scripts/update.py --template "$P6" 2>&1) || c=$?; tap_status "$c" 1
grep -q '# C' "$U12/.claude/skills/debug/SKILL.md" && es -f "$U12/scripts/nuevo-c.sh" && es -z "$(git -C "$U12" status --porcelain)" && es "$c" -ne 0 \
  && grep -q 'does not contain the commit' <<<"$s" && ! grep -q Traceback <<<"$s"
tap_check $? "grow.py + update.py: el tag B no contiene C, así que update.py no degrada ni borra lo que trajo grow.py"
(cd "$P6" && echo 1.1.0 >VERSION && git add -A && git commit -qm v1.1.0 && git tag v1.1.0) >/dev/null 2>&1
c=0; s=$(trap - ERR; cd "$U12" && python3 scripts/update.py --template "$P6" 2>&1) || c=$?; tap_status "$c" 0
es "$c" -eq 0 && grep -q '# C' "$U12/.claude/skills/debug/SKILL.md" && es -f "$U12/scripts/nuevo-c.sh" \
  && grep -q '"version": "1.1.0"' "$U12/.agent-kit.json"
tap_check $? "grow.py + update.py: con un tag que sí contiene C, update.py vuelve a andar" "grow.py + update.py: con un tag que sí contiene C, update.py vuelve a andar (salida: $(tail -1 <<<"$s"))"

# Un ref que no está en la plantilla clonada (otro --template, un fork con otra historia): update.py frena sin tocar nada.
U13="$TMP/usuario-ref-ajeno"; (repo "$U13") >/dev/null 2>&1
cd "$U13" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
es "$TAP_RC" -eq 0; tap_check $? "la instalación de preparación de usuario-ref-ajeno sale con 0"
cd "$TMP" || exit 1
(cd "$U13" && rm -rf .agent-kit/pending && git add -A && git commit -qm instala) >/dev/null 2>&1
REF13=$(python3 -c "import json; print(json.load(open('$U13/.agent-kit.json'))['ref'])")
c=0; s=$(trap - ERR; cd "$U13" && python3 scripts/update.py --template "$P5" 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0 && grep -qi 'does not have the commit' <<<"$s" && ! grep -q Traceback <<<"$s" && es -z "$(git -C "$U13" status --porcelain)" \
  && grep -q "\"ref\": \"$REF13\"" "$U13/.agent-kit.json"
tap_check $? "update.py frena sin tocar nada si el ref instalado no está en la plantilla clonada" "update.py frena sin tocar nada si el ref instalado no está en la plantilla clonada (salida: $(tail -1 <<<"$s"))"

# The kit is English-only (#456): --lang es stops, as an option of install.py and as one of the init after `--`, and writes nothing.
for malo in "--lang es" "-- --lang es"; do
  U11="$TMP/usuario-lang"; rm -rf "$U11"
  (repo "$U11") >/dev/null 2>&1
  c=0
  # shellcheck disable=SC2086  # $malo is split on purpose
  s=$(trap - ERR; cd "$U11" && PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P" $malo 2>&1) || c=$?; tap_status "$c" 1; tap_no_traceback "$s"
  [ "$c" -eq 1 ] && grep -q 'English-only' <<<"$s"; tap_check $? "456: the installer with <option> stops with a message that says the kit is English-only" "456: the installer with $malo stops with the message (status $c: $(tail -1 <<<"$s"))"
  [ -z "$(git -C "$U11" status --porcelain --ignored)" ]; tap_check $? "456: the installer with <option> writes nothing" "456: the installer with $malo writes nothing"
done
c=0; s=$(trap - ERR; python3 "$RAIZ/scripts/install.py" 2>&1) || c=$?; tap_status "$c" 1
grep -q '^install[.]py: Usage' <<<"$s" && ! grep -q -- '--lang' <<<"$s"; tap_check $? "456: the usage of the installer does not offer --lang"

# Fuera de un repo git, o dentro de la plantilla: error claro.
mkdir -p "$TMP/vacio"
c=0; s=$(trap - ERR; cd "$TMP/vacio" && PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P" 2>&1) || c=$?; tap_status "$c" 1
[ "$c" -ne 0 ] && grep -qi "git repo" <<<"$s"; tap_check $? "fuera de un repo git falla con un mensaje claro"

# Migración a la validación estructurada del rojo (#154): un repo que ya tiene su docs/agents-map.json recibe
# la sección red sin perder lo suyo, y el mapa del kit queda en pending para integrar el resto.
cat >"$TMP/map-view.py" <<'PY'
import json, sys
m = json.load(open("docs/agents-map.json"))
q = sys.argv[1]
if q == "names":
    print(",".join(x["name"] for x in m.get("red", [])))
elif q == "keys":
    print(",".join(m))
elif q == "bash":
    e = [x for x in m.get("red", []) if x.get("name") == "bash"]
    print(len(e), e[0]["format"], e[0]["when"][0], "{out}" in e[0]["run"]) if e else print(0)
elif q == "propio":
    print(m.get("propio"), ",".join(m.get("ignore_check", [])), len(m.get("docs", [])))
PY
U12R="$TMP/usuario-mapa"
repo_con_mapa() { # repo_con_mapa <dir> <json del mapa>
  repo "$1"
  printf '%s\n' "$2" >docs/agents-map.json
  git add -A
  git commit -qm mapa
}
(repo_con_mapa "$U12R" '{"docs": [], "propio": 1}') >/dev/null 2>&1
cd "$U12R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
m=$(python3 "$TMP/map-view.py" propio 2>&1)
n=$(python3 "$TMP/map-view.py" names 2>&1)
[ "$m $n" = "1  0 bash" ]
tap_check $? "install agrega la sección red al docs/agents-map.json del repo sin perder lo suyo"
es -f ".agent-kit/pending/docs/agents-map.json"
tap_check $? "install deja el mapa completo del kit en pending para integrar el resto"
grep -q "red-per-runner" <<<"$s"
tap_check $? "install avisa que agregó red y remite a la guía por runner"
cd "$TMP" || exit 1

U13R="$TMP/usuario-mapa-red"
(repo_con_mapa "$U13R" '{"red": [{"name": "pytest", "when": ["**/test_*.py"], "run": "pytest --junitxml={out}", "format": "junit"}]}') >/dev/null 2>&1
cd "$U13R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
n=$(python3 "$TMP/map-view.py" names 2>&1)
[ "$n" = "pytest" ]
tap_check $? "install no toca la sección red que el repo ya tenía"
cd "$TMP" || exit 1

U14R="$TMP/usuario-sin-mapa"
(repo "$U14R") >/dev/null 2>&1
cd "$U14R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
n=$(python3 "$TMP/map-view.py" names 2>&1)
[ "$n" = "bash" ]
tap_check $? "install en un repo sin mapa trae el del kit con la sección red"
cd "$TMP" || exit 1

# Un mapa ilegible del repo queda como estaba, va el del kit a pending y el resumen avisa sin decir que agregó red.
U15R="$TMP/usuario-mapa-roto"
(repo_con_mapa "$U15R" 'esto no es json') >/dev/null 2>&1
cd "$U15R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
m=$(cat docs/agents-map.json)
[ "$m" = "esto no es json" ]
tap_check $? "install con un mapa ilegible lo deja como estaba"
grep -q "could not check" <<<"$s"
tap_check $? "install con un mapa ilegible avisa que no pudo revisar la sección red"
grep -q "I added" <<<"$s"
[ $? -eq 1 ]
tap_check $? "install con un mapa ilegible no dice que agregó red"
cd "$TMP" || exit 1

# El glosario y el mapa de contextos (ADR-003, #219): el repo los recibe como un proyecto nuevo, el glosario que ya tiene en otra ruta
# no se pisa, y el índice del proyecto que no los enlaza se avisa.
cat >"$TMP/ddd-view.py" <<'PY'
import json
m = json.load(open("docs/agents-map.json"))
print(json.dumps(m.get("contexts", "sin sección"), sort_keys=True))
PY
# check-docs.py sale con 1 cuando algo falla, y en un rojo un programa que sale con 1 no se distingue de un crash: este script lo corre y
# imprime su estado en la primera línea (y lo que dijo después), así el caso compara el estado y no depende de cómo termina.
cat >"$TMP/check-docs-status.py" <<'PY'
import subprocess
r = subprocess.run(["python3", "scripts/agents/check-docs.py"], capture_output=True, text=True)
print(r.returncode)
print(r.stdout + r.stderr)
PY
U16R="$TMP/usuario-ddd"
(repo_con_mapa "$U16R" '{"docs": [], "propio": 1}') >/dev/null 2>&1
cd "$U16R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
es -f docs/reference/glossary.md && es -f docs/reference/contexts.md
tap_check $? "[ddd] install trae el glosario y el mapa de contextos"
m=$(python3 "$TMP/ddd-view.py" 2>&1)
[ "$m" = "[]" ]
tap_check $? "[ddd] install agrega la sección contexts vacía al mapa del repo"
m=$(python3 "$TMP/map-view.py" propio 2>&1)
[[ "$m" == "1 "* ]]
tap_check $? "[ddd] install conserva lo suyo del mapa al agregar contexts"
[[ "$s" == *"docs/README.md does not link docs/reference/glossary.md"* ]]
tap_check $? "[ddd] install avisa que el docs/README.md del repo no enlaza el glosario"
[[ "$s" == *"(reference/contexts.md)"* ]]
tap_check $? "[ddd] el aviso dice qué enlace agregar"
cd "$TMP" || exit 1

U17R="$TMP/usuario-ddd-chico"
(repo "$U17R") >/dev/null 2>&1
cd "$U17R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --small --template "$P"
es -f docs/glossary.md && es -f docs/contexts.md
tap_check $? "[ddd chico] install --small trae docs/glossary.md y docs/contexts.md"
[[ "$s" == *"docs/README.md does not link docs/glossary.md"* ]]
tap_check $? "[ddd chico] install --small avisa que el índice del repo no enlaza el glosario"
cd "$TMP" || exit 1

# Un glosario propio en otra ruta: no se pisa ni se duplica, y el resumen lo dice.
U18R="$TMP/usuario-glosario"
(repo "$U18R" && cd "$U18R" && printf '# Glosario de mi app\n\ncliente: quien paga\n' >docs/glosario.md && printf '{"docs": [], "sensitive": []}\n' >docs/agents-map.json && git add -A && git commit -qm glosario) >/dev/null 2>&1
cd "$U18R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
g=$(cat docs/glosario.md 2>&1)
[ "$g" = "$(printf '# Glosario de mi app\n\ncliente: quien paga')" ]
tap_check $? "[ddd glosario propio] install no toca el glosario del repo"
[[ "$s" == *"docs/glosario.md"*"glossary"* ]]
tap_check $? "[ddd glosario propio] install avisa que el repo ya tiene un glosario en otra ruta y lo nombra"
es -f docs/reference/glossary.md
tap_check $? "[ddd glosario propio] el glosario del kit se instala junto al del repo, en docs/reference/"
[ ! -e .agent-kit/pending/docs/reference/glossary.md ]
tap_check $? "[ddd glosario propio] nada va a pending por el glosario"
git add -A
chk=""
tap_run chk 0 python3 "$TMP/check-docs-status.py"
[[ "$chk" == 0$'\n'* ]]
tap_check $? "[ddd glosario propio] check-docs.py corre limpio tras instalar: contexts.md y el README enlazan un glosario que existe" "check-docs.py: $chk"
cd "$TMP" || exit 1

# Un índice que ya enlaza el glosario y el mapa de contextos no recibe el aviso de enlace.
U20R="$TMP/usuario-indice-enlazado"
(repo "$U20R" && cd "$U20R" && mkdir -p docs && printf '# Docs\n\n- [Glossary](reference/glossary.md)\n- [Contexts](reference/contexts.md)\n' >docs/README.md && git add -A && git commit -qm indice) >/dev/null 2>&1
cd "$U20R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
[[ "$s" != *"does not link"* ]]
tap_check $? "[ddd enlazado] install no avisa de enlaces cuando el docs/README.md del repo ya los tiene"
cd "$TMP" || exit 1

# --small no tiene sección contexts (ADR-003 D3): con un mapa ilegible no se pide agregarla a mano.
U21R="$TMP/usuario-chico-mapa-roto"
(repo_con_mapa "$U21R" 'esto no es json') >/dev/null 2>&1
cd "$U21R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --small --template "$P"
[[ "$s" != *'"contexts": []'* ]]
tap_check $? "[ddd chico mapa roto] install --small con un mapa ilegible no pide agregar contexts"
cd "$TMP" || exit 1

# Un glosario que es de otro (una dependencia vendida) no es el glosario del repo: el del kit se instala igual.
U19R="$TMP/usuario-glosario-vendido"
(repo "$U19R" && cd "$U19R" && mkdir -p node_modules/x vendor/y && printf '# Glossary de x\n' >node_modules/x/GLOSSARY.md && printf '# Glossary de y\n' >vendor/y/glossary.md && git add -f -A && git commit -qm vendido) >/dev/null 2>&1
cd "$U19R" || exit 1
tap_run s 0 env PATH="$TMP/bin:$PATH" python3 "$RAIZ/scripts/install.py" Demo main --template "$P"
es -f docs/reference/glossary.md
tap_check $? "[ddd glosario vendido] un glossary.md de node_modules o vendor no cuenta como el glosario del repo"
cd "$TMP" || exit 1

# La línea del flujo (#181): con -- --flow-line el kit trae statusLine; entra si el proyecto no tiene uno propio.
# Va al final: importa el install.py real, y la corrida anidada de test-tap.sh (#139) usa uno falso que corta antes.
python3 - "$RAIZ/scripts" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[1])
from install import fusionar_settings
kit = json.dumps({"hooks": {}, "statusLine": {"type": "command", "command": "python3 scripts/agents/flow.py --statusline"}})
con = json.loads(fusionar_settings('{"hooks": {}, "model": "sonnet"}', kit))
assert "flow.py" in con["statusLine"]["command"] and con["model"] == "sonnet", con
propio = '{"hooks": {}, "statusLine": {"type": "command", "command": "mi-linea"}}'
assert fusionar_settings(propio, kit) is None  # nothing to add: its own status line stays
PY
tap_check $? "el instalador agrega el statusLine de --flow-line y no pisa una status line propia"

# Con una status line propia, los hooks --busy de la línea del flujo tampoco entran (no hay nada que mover).
python3 - "$RAIZ/scripts" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[1])
from install import fusionar_settings
busy = {"hooks": [{"type": "command", "command": "python3 scripts/agents/flow.py --busy on"}]}
kit = json.dumps({"hooks": {"UserPromptSubmit": [busy]}, "statusLine": {"type": "command", "command": "python3 scripts/agents/flow.py --statusline"}})
propio = '{"hooks": {}, "statusLine": {"type": "command", "command": "mi-linea"}}'
assert fusionar_settings(propio, kit) is None, "its own status line: nothing from the flow line goes in"
con = json.loads(fusionar_settings('{"hooks": {}}', kit))
assert con["hooks"]["UserPromptSubmit"] and con["statusLine"], con
PY
tap_check $? "el instalador agrega los hooks --busy solo si entra el statusLine de la línea del flujo"

tap_done
