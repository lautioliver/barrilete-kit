#!/usr/bin/env bash
# shellcheck disable=SC2319  # "<condition>; tap_check $?" is the pattern of the tests (tap.sh)
# The kit is English-only (#456): only the README has a Spanish sibling (README.es.md). Tests what check-docs.py and
# agents_map.py do with that pair and with any other .es file, plus the ADR indexes and the guides of the skills.
# It runs on a copy of the repo, so it does not touch the working tree.
# Uso: bash scripts/agents/test-i18n.sh
# shellcheck disable=SC2016  # los backticks y $ de los regex y del Markdown son literales
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/test-i18n-XXXXXX")
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
tap_at_exit "rm -rf \"\$TMP\""
export AGENT_KIT_NO_RULES_SYNC=1  # the init does not clone the rules repo here (#290)
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=t@t
unset BASE
# Ningún git de la prueba corre gc ni mantenimiento automático (#224, #239): ver scripts/agents/git-quiet.sh.
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/git-quiet.sh"
git_quiet_env
cfg=$(git -C "$TMP" config --list 2>/dev/null)
grep -qxF gc.auto=0 <<<"$cfg"; tap_check $? "los git de la prueba no corren gc automático"
grep -qxF maintenance.auto=false <<<"$cfg"; tap_check $? "los git de la prueba no corren mantenimiento automático"

copia() {
  rm -rf "$TMP/r" || true  # best effort: the copy of an earlier case may have read-only files
  mkdir -p "$TMP/r"
  (cd "$RAIZ" && git ls-files -co --exclude-standard -z | tar --null -T - -cf - 2>/dev/null || true) | tar -xf - -C "$TMP/r"  # a file the index lists and the tree lost only warns
  (cd "$TMP/r" && git init -q -b main && git add -A && git commit -qm base)
}
check() {
  local o c=0
  o=$(trap - ERR; cd "$TMP/r" && python3 scripts/agents/check-docs.py 2>&1) || c=$?
  tap_status "$c" 1
  tap_no_traceback "$o"
  printf '%s\n' "$o"
}

# The kit itself: no Spanish sibling is left except the README's, and nothing asks for one.
sobran=$(cd "$RAIZ" && git ls-files -co --exclude-standard | grep -E '\.es\.[a-z]+$' | grep -vx 'README.es.md' | while read -r f; do [ ! -e "$f" ] || echo "$f"; done || :)
[ -z "$sobran" ]; tap_check $? "456: README.es.md is the only .es file of the kit" "456: README.es.md is the only .es file of the kit ($(grep -c . <<<"$sobran") others)"
[ ! -e "$RAIZ/.claude/i18n" ] && [ ! -e "$RAIZ/.github/i18n" ]; tap_check $? "456: the kit has no .claude/i18n nor .github/i18n"
! grep -q '"parity' "$RAIZ/docs/agents-map.json"; tap_check $? "456: the map has no parity switch"
! grep -qF '.es.' "$RAIZ/docs/agents-map.json"; tap_check $? "456: the map names no .es file"
! grep -q '"language"' "$RAIZ/.agent-kit.json"; tap_check $? "456: the kit's own .agent-kit.json has no language"
copia; s=$(check)
[ "$s" = "Docs OK." ]; tap_check $? "456: check-docs passes on the kit" "456: check-docs passes on the kit (output: $s)"

# A document of its own needs no sibling, and a sibling is an error: the message names the file.
copia; printf '# Sample\n' >"$TMP/r/docs/sample.md"
s=$(check)
! grep -q 'sample' <<<"$s"; tap_check $? "456: a new X.md without a sibling passes"
while read -r f; do
  copia; mkdir -p "$TMP/r/$(dirname "$f")"; printf '# Muestra\n' >"$TMP/r/$f"
  s=$(check)
  grep -qF -- "- $f: the kit is English-only" <<<"$s"; tap_check $? "456: a Spanish sibling <file> fails with its path" "456: a Spanish sibling $f fails with its path"
done <<'ARCHIVOS'
docs/sample.es.md
docs/llms.es.txt
.github/labels.es.yml
.claude/skills/debug/SKILL.es.md
profiles/small/AGENTS.es.md
packages/pi/README.es.md
ARCHIVOS
# In a project (no init-template.sh) its .es files are its own.
copia; rm "$TMP/r/scripts/init-template.sh"; printf '# Muestra\n' >"$TMP/r/docs/sample.es.md"; rm "$TMP/r/README.es.md"
s=$(check)
! grep -q 'English-only\|README.es.md' <<<"$s"; tap_check $? "456: in a project, an .es file of its own or a README without a sibling is not an error"

# The README pair: README.es.md exists and keeps the structure of README.md.
copia; rm "$TMP/r/README.es.md"
s=$(check)
grep -qF -- '- README.md: missing its Spanish sibling README.es.md' <<<"$s"; tap_check $? "README: without README.es.md it fails"
copia; printf '\n## Extra\n' >>"$TMP/r/README.es.md"
s=$(check)
grep -Eq -- '- README.es.md: [0-9]+ headings, but README.md has [0-9]+' <<<"$s"; tap_check $? "README: different headings fail with both files"
copia; printf '\n```\nx\n```\n' >>"$TMP/r/README.es.md"
s=$(check)
grep -Eq -- '- README.es.md: [0-9]+ code blocks, but README.md has [0-9]+' <<<"$s"; tap_check $? "README: different code blocks fail with both files"
# A "# comment" inside a fence is not a heading, and a four-backtick fence that wraps a three-backtick one is one block.
copia
for f in README.md README.es.md; do printf '\n````md\n```bash\n# %s\n```\n````\n\n~~~\n# %s\n~~~\n' "$f" "$f" >>"$TMP/r/$f"; done
printf '\n~~~\nx\n~~~\n' >>"$TMP/r/README.es.md"
s=$(check)
grep -q 'README.es.md: .* code blocks' <<<"$s" && ! grep -q 'README.es.md: .* headings' <<<"$s"; tap_check $? "README: fences of four backticks and of ~~~ count as blocks, and their comments are not headings"

# labels.yml: labels.py reads it line by line, so another YAML shape would lose a label or an alias without a word.
copia
perl -0pi -e 's/^- name: "type:bug"/-   name: "type:bug"/m' "$TMP/r/.github/labels.yml"
s=$(check)
grep -q '.github/labels.yml: .*items.*blocks' <<<"$s"; tap_check $? "labels: un ítem con formato que el parser no lee (-   name:) falla en vez de perderse"
while IFS='|' read -r archivo nombre buscar poner; do
  copia
  perl -0pi -e "s/$buscar/$poner/mg" "$TMP/r/$archivo"
  s=$(check)
  grep -Eq "^- $archivo:[0-9]+: .*format not supported" <<<"$s"; tap_check $? "labels: <nombre> falla en vez de perderse" "labels: $nombre falla en vez de perderse ($archivo)"
done <<'FORMATOS'
.github/labels.yml|aliases en una línea|aliases:\n    - "\x74ipo:bug"|aliases: ["\x74ipo:bug"]
.github/labels.yml|alias con comentario|- "\x74ipo:bug"|- "\x74ipo:bug"  # old
.github/labels.yml|alias sin espacio tras el guion|^    - "\x74ipo:bug"|    -"\x74ipo:bug"
.github/labels.yml|alias con varios espacios tras el guion|^    - "\x74ipo:bug"|    -   "\x74ipo:bug"
.github/labels.yml|alias suelto fuera de aliases|^- name: "type:bug"|- name: "type:bug"\n    - "suelto"
.github/labels.yml|guion solo en su línea|^- name: "type:bug"|-\n  name: "type:bug"
.github/labels.yml|lista indentada|^- name: "type:bug"|  - name: "type:bug"
profiles/small/.github/labels.yml|aliases en una línea|aliases:\n    - "\x74ipo:bug"|aliases: ["\x74ipo:bug"]
FORMATOS

# The warning of the PR: agents_map.py says when the README changed on one side only (docs.yml turns it into a ::warning::).
copia
(cd "$TMP/r" && git checkout -qb feat && echo "More." >>README.md && git commit -qam change)
s=$(cd "$TMP/r" && python3 scripts/agents/agents_map.py --base main 2>&1)
grep -q 'README.md changed but its sibling README.es.md did not (UNPAIRED)' <<<"$s"; tap_check $? "agents_map.py warns if README.md changes without README.es.md"
(cd "$TMP/r" && echo "Más." >>README.es.md && git commit -qam sibling)
s=$(cd "$TMP/r" && python3 scripts/agents/agents_map.py --base main 2>&1)
! grep -q 'UNPAIRED' <<<"$s"; tap_check $? "agents_map.py does not warn if both changed"
copia
(cd "$TMP/r" && printf '# A\n' >docs/sample.md && printf '# A\n' >docs/sample.es.md && git add -A && git commit -qm pair && git checkout -qb feat && echo "More." >>docs/sample.md && git commit -qam change)
s=$(cd "$TMP/r" && python3 scripts/agents/agents_map.py --base main 2>&1)
grep -q 'Sensitive paths' <<<"$s" && ! grep -q 'UNPAIRED' <<<"$s"; tap_check $? "456: agents_map.py pairs only the README"
grep -q 'UNPAIRED' "$RAIZ/.github/workflows/docs.yml"; tap_check $? "docs.yml convierte el aviso del mapa en un ::warning::"
[ "$(grep -c 'X[.]es[.]md' "$RAIZ/.github/workflows/docs.yml" || :)" = 0 ]; tap_check $? "456: docs.yml does not name the X.es.md files that are gone"
grep -q '::warning::.*README.md or README.es.md' "$RAIZ/.github/workflows/docs.yml"; tap_check $? "456: the warning of docs.yml names the READMEs, the only pair left"

# R-6: this repo writes its commits and PR titles in English too, and says so where the convention is documented.
for f in AGENTS.md docs/github-naming-convention.md .claude/skills/git-workflow/SKILL.md; do
  grep -q 'In this repo (the template itself).* in English too' "$RAIZ/$f"; tap_check $? "456: <file> says that the commits and PR titles of this repo are in English too" "456: $f says that the commits and PR titles of this repo are in English too"
  [ "$(grep -ci 'descriptions.*in Spanish[.]' "$RAIZ/$f" || :)" = 0 ]; tap_check $? "456: <file> does not say that this repo writes its descriptions in Spanish" "456: $f does not say that this repo writes its descriptions in Spanish"
done

# The init and the scripts that the projects already have (v1.0.0 to v2.3.0): their update.py passes `--lang es` with AGENT_KIT_DATE, and
# the project moves to English; their grow.py passes it without the date, like a person, and gets told what to do.
# iniciar <args>: the init of the kit in a fresh copy; leaves the output in $s and the status in $c.
iniciar() {
  copia
  c=0; s=$(trap - ERR; cd "$TMP/r" && ./scripts/init-template.sh Demo main "$@" 2>&1) || c=$?; tap_status "$c" 1
}
iniciar --lang es
grep -q 'run scripts/update.py first' <<<"$s"; tap_check $? "456: the message of --lang es says what to do if an installed grow.py ran the init"
for fecha in 2026-01-01 ""; do  # update.py passes it empty when .agent-kit.json has no date
  export AGENT_KIT_DATE="$fecha"
  iniciar --lang es
  [ "$c $(find "$TMP/r" -name '*.es.*' -not -path '*/.git/*' | grep -c . || :) $(grep -c '"project": "Demo"' "$TMP/r/.agent-kit.json" 2>/dev/null || :) $(grep -c '"language"' "$TMP/r/.agent-kit.json" 2>/dev/null || :)" = "0 0 1 0" ]
  tap_check $? "456: --lang es from the update.py of an installed project (AGENT_KIT_DATE) installs in English" "456: --lang es with AGENT_KIT_DATE='$fecha' installs in English (status $c: $(tail -2 <<<"$s"))"
done
iniciar --lang fr
[ "$c$(git -C "$TMP/r" status --porcelain)" = 1 ]; tap_check $? "456: any other language is rejected even from update.py"
unset AGENT_KIT_DATE

# README: it says how to install, with no language option.
! grep -q -- '--lang' "$RAIZ/README.md" "$RAIZ/README.es.md"; tap_check $? "456: the READMEs do not offer --lang"
grep -q 'CHANGELOG.md#tabla-de-renombres' "$RAIZ/README.md" && grep -q 'CHANGELOG.md#tabla-de-renombres' "$RAIZ/README.es.md"; tap_check $? "los README avisan a dónde se mudaron los docs con nombre en español (tabla de renombres del CHANGELOG)"
grep -q 'ADR unchanged: <reason>' "$RAIZ/AGENTS.md" && ! grep -q 'looks for that exact Spanish text' "$RAIZ/AGENTS.md"; tap_check $? "AGENTS.md nombra 'ADR unchanged: <reason>' como el literal del check, sin decir que busca el texto en español"

# Un 'Ámbito: kit' con final de línea CRLF tampoco lo borra el init.
copia
printf '# ADR-099 — Prueba\r\n\r\n## Status\r\n\r\nAccepted\r\n\r\nÁmbito: kit\r\n' >"$TMP/r/docs/decisions/ADR-099-prueba.md"
s=$(check)
grep -q 'Warning: .*ADR-099-prueba.md.*Ámbito: kit.*trailing' <<<"$s"; tap_check $? "un 'Ámbito: kit' con final de línea CRLF avisa que el init no lo borra"

# Los índices de ADRs (docs/README.md y docs/llms.txt) tienen que listar cada ADR.
copia
grep -v 'ADR-001-language' "$TMP/r/docs/README.md" >"$TMP/r/x" && mv "$TMP/r/x" "$TMP/r/docs/README.md"
s=$(check)
grep -q 'docs/README.md: the ADR ADR-001-language-labels-and-names-in-english.md is missing from the index' <<<"$s"; tap_check $? "índices: un ADR que falta en docs/README.md falla"
copia
grep -v 'ADR-001-language' "$TMP/r/docs/llms.txt" >"$TMP/r/x" && mv "$TMP/r/x" "$TMP/r/docs/llms.txt"
s=$(check)
grep -q 'docs/llms.txt: the ADR ADR-001-language-labels-and-names-in-english.md is missing from the index' <<<"$s"; tap_check $? "índices: un ADR que falta en docs/llms.txt falla"
copia
s=$(check)
! grep -q 'missing from the index' <<<"$s"; tap_check $? "índices: la plantilla tal como está lista el ADR en los dos (README y llms)"

# Los ADRs del kit que los proyectos instalan viven en docs/decisions/kit/ (decidido por @lautioliver, 2026-10-17): la numeración
# del proyecto en docs/decisions/ queda libre. check-docs los lee, y dos ADRs con el mismo número en carpetas distintas no se pisan.
KITADR=ADR-002-structured-red-validation.md
[ -f "$RAIZ/docs/decisions/kit/$KITADR" ] && ! ls "$RAIZ"/docs/decisions/ADR-002-* >/dev/null 2>&1
tap_check $? "el ADR-002 vive en docs/decisions/kit/ y no queda uno suelto en docs/decisions/"
for indice in docs/README.md docs/llms.txt; do
  copia
  grep -v "$KITADR" "$TMP/r/$indice" >"$TMP/r/x" && mv "$TMP/r/x" "$TMP/r/$indice"
  s=$(check)
  grep -q "$indice: the ADR kit/$KITADR is missing from the index" <<<"$s"; tap_check $? "índices: un ADR de kit/ que falta en <indice> falla (con su ruta kit/)" "índices: un ADR de kit/ que falta en $indice falla (con su ruta kit/)"
done
# Mismo número en las dos carpetas: cada uno se pide por su ruta; el índice del de kit/ no cubre al de afuera (ni al revés).
copia
printf '# ADR-002 — Otro\n\n## Status\n\nAccepted\n' >"$TMP/r/docs/decisions/ADR-002-otro.md"
s=$(check)
grep -q 'docs/README.md: the ADR ADR-002-otro.md is missing from the index' <<<"$s" && ! grep -q "the ADR kit/$KITADR is missing" <<<"$s"
tap_check $? "mismo número 002 en docs/decisions/ y en kit/: el índice del de kit/ no tapa al otro"
copia
cp "$TMP/r/docs/decisions/kit/$KITADR" "$TMP/r/docs/decisions/$KITADR"
s=$(check)
grep -q "docs/README.md: the ADR $KITADR is missing from the index" <<<"$s" && ! grep -q "the ADR kit/$KITADR is missing" <<<"$s"
tap_check $? "mismo nombre en docs/decisions/ y en kit/: el índice del de kit/ no cubre al de afuera"
copia
printf '# ADR-002 — Otro\n\n## Status\n\nAccepted\n' >"$TMP/r/docs/decisions/ADR-002-otro.md"
for indice in docs/README.md docs/llms.txt; do printf -- '- [ADR-002 otro](decisions/ADR-002-otro.md)\n' >>"$TMP/r/$indice"; done
s=$(check)
! grep -q 'missing from the index' <<<"$s"; tap_check $? "mismo número 002 en las dos carpetas, cada uno con su línea en los dos índices: no falla"
# Un ADR de kit/ es de los que el proyecto instala: con 'Ámbito: kit' (o 'Scope: kit') se contradice (el init borra solo los de docs/decisions/).
for linea in 'Ámbito: kit' 'Scope: kit'; do
  copia
  printf '\n%s\n' "$linea" >>"$TMP/r/docs/decisions/kit/$KITADR"
  s=$(check)
  grep -q "Warning: .*kit/$KITADR.*$linea.*installed" <<<"$s"; tap_check $? "un ADR de kit/ con '<linea>' avisa que se instala igual (el init solo borra los de docs/decisions/)" "un ADR de kit/ con '$linea' avisa que se instala igual (el init solo borra los de docs/decisions/)"
done
# Una mención ADR-NNN se resuelve contra las dos carpetas: la de kit/ existe, una inexistente no.
copia
printf '\nSee ADR-002 and ADR-077.\n' >>"$TMP/r/docs/README.md"
s=$(check)
grep -q 'ADR-077 does not exist' <<<"$s" && ! grep -q 'ADR-002 does not exist' <<<"$s"; tap_check $? "una mención ADR-002 se resuelve con el de kit/; ADR-077 no existe y falla"

# "Scope: kit" no lo borra el init (solo "Ámbito: kit"): check-docs avisa, sin fallar.
copia
printf '# ADR-099 — Prueba\n\n## Status\n\nAccepted\n\nScope: kit\n' >"$TMP/r/docs/decisions/ADR-099-prueba.md"
s=$(check)
grep -q 'Warning: .*ADR-099-prueba.md.*Scope: kit.*Ámbito: kit' <<<"$s"; tap_check $? "un ADR con 'Scope: kit' da un aviso que dice que el init solo borra 'Ámbito: kit'"
copia
s=$(check)
! grep -q 'Scope: kit' <<<"$s"; tap_check $? "sin 'Scope: kit' en ningún ADR no hay aviso"
# En un proyecto (sin init-template.sh) un ADR propio con esa línea es suyo: no hay nada que borrar, no hay aviso.
copia
rm "$TMP/r/scripts/init-template.sh"
printf '# ADR-099 — Prueba\n\n## Status\n\nAccepted\n\nScope: kit\n' >"$TMP/r/docs/decisions/ADR-099-prueba.md"
s=$(check)
! grep -q 'Scope: kit' <<<"$s"; tap_check $? "sin init-template.sh (un proyecto) un ADR con 'Scope: kit' no da aviso"

# Un 'Ámbito: kit ' con espacio al final tampoco lo borra el init (grep -x exacto): avisa.
copia
printf '# ADR-099 — Prueba\n\n## Estado\n\nAceptado\n\nÁmbito: kit \n' >"$TMP/r/docs/decisions/ADR-099-prueba.md"
s=$(check)
grep -q 'Warning: .*ADR-099-prueba.md.*Ámbito: kit.*trailing' <<<"$s"; tap_check $? "un 'Ámbito: kit' con espacios al final avisa que el init no lo borra"

# #158: en un proyecto (sin scripts/init-template.sh) un ADR de kit/ que falta en un índice es un aviso, no un error: un update.py
# que deja un conflicto en docs/README.md no puede dejar en rojo el CI de docs. En el kit mismo sigue siendo un error (arriba).
# Sin init-template.sh el mapa de la copia conserva sus TODO de plantilla (errores que no son de este caso) y el check sale con 1
# antes y después: lo que se compara es que el índice no agrega ningún error, que es lo que decide si el CI de docs se pone en rojo.
copia
rm "$TMP/r/scripts/init-template.sh"
base=$(check | grep '^- ' | sort) || true
for indice in docs/README.md docs/llms.txt; do
  copia
  rm "$TMP/r/scripts/init-template.sh"
  grep -v "$KITADR" "$TMP/r/$indice" >"$TMP/r/x" && mv "$TMP/r/x" "$TMP/r/$indice"
  s=$(check)
  grep -q "Warning: .*$indice: the ADR kit/$KITADR is missing from the index" <<<"$s" && [ "$(grep '^- ' <<<"$s" | sort)" = "$base" ]
  tap_check $? "proyecto (sin init-template.sh): un ADR de kit/ que falta en <indice> es un aviso y no agrega ningún error" "proyecto (sin init-template.sh): un ADR de kit/ que falta en $indice es un aviso y no agrega ningún error"
done
copia
rm "$TMP/r/scripts/init-template.sh"
grep -v "decisions/ADR-001-" "$TMP/r/docs/README.md" >"$TMP/r/x" && mv "$TMP/r/x" "$TMP/r/docs/README.md"
s=$(check)
grep -q -- '- docs/README.md: the ADR ADR-001-language-labels-and-names-in-english.md is missing from the index' <<<"$s"
tap_check $? "proyecto: un ADR propio (docs/decisions/) que falta en el índice sigue siendo un error"
# La guía de tap_run (#173): las variantes que tap_run no rechaza se nombran como prohibidas, en implement-issue y review-pr.
for skill in implement-issue review-pr; do
  f="$RAIZ/.claude/skills/$skill/SKILL.md"
  for v in 'eval f' 'builtin eval' 'env bash -c' 'bash --norc -c' 'ksh -c' 'xargs sh -c'; do
    grep -qF -- "\`$v\`" "$f"
    tap_check $? "[<skill>] la guía nombra como prohibida una variante de tap_run que no rechaza" "[$skill] falta la variante $v"
  done
  v='a backtick or a `$(…)` inside an `sh -c` script'
  grep -qF -- "$v" "$f"
  tap_check $? "[<skill>] la guía nombra la comilla invertida dentro de un sh -c como prohibida" "[$skill] falta: $v"
  # El runner de #182 (#189): la guía lo acepta en un rojo solo con el marcador que imprime el código bajo prueba.
  v='the runner of #182'; m='that only the code under test prints in `$out`'
  grep -qF -- "$v" "$f"
  tap_check $? "[<skill>] la guía nombra el runner de #182 como la forma que se acepta en un rojo" "[$skill] falta: $v"
  grep -qF -- "$m" "$f"
  tap_check $? "[<skill>] la guía acepta el runner de #182 en un rojo solo con el marcador del código bajo prueba" "[$skill] falta: $m"
  # Un segundo marcador prueba que el test anidado llegó al paso bajo prueba: un crash anidado no es un caso fallido (#189).
  m2='a second marker'
  grep -qF -- "$m2" "$f"
  tap_check $? "[<skill>] la guía pide para el rojo un segundo marcador que pruebe que el test anidado llegó al paso bajo prueba" "[$skill] falta: $m2"
  # La forma del caso para un rojo: el marcador y el estado en dos tap_check, nunca grep && [ ].
  m3='separate `tap_check`'
  grep -qF -- "$m3" "$f"
  tap_check $? "[<skill>] la guía nombra la forma del caso para un rojo que separa el marcador y el estado" "[$skill] falta: $m3"
  # La comprobación del segundo marcador pasa en el rojo: si falla, un crash anidado quedaría entre los casos fallidos (#189).
  m4='the check of the second marker passes in the red'
  grep -qF -- "$m4" "$f"
  tap_check $? "[<skill>] la guía exige que la comprobación del segundo marcador pase en el rojo" "[$skill] falta: $m4"
  # Un crash anidado antes del paso bajo prueba no es un caso fallido; uno en el paso se acepta (#211).
  m6='a nested crash before the step under test is not a failed case'
  grep -qF -- "$m6" "$f"
  tap_check $? "[<skill>] la guía dice que un crash anidado antes del paso bajo prueba no es un caso fallido" "[$skill] falta: $m6"
  m7='a crash in the step under test is accepted as a failed case'
  grep -qF -- "$m7" "$f"
  tap_check $? "[<skill>] la guía acepta como caso fallido un crash en el paso bajo prueba" "[$skill] falta: $m7"
  # El caso del segundo marcador se reconoce por su id (#211) y otro caso comprueba que existe el rc-file.
  m8='id starts with `second marker:`'; m9='the `rc-file` exists'
  grep -qF -- "$m8" "$f"
  tap_check $? "[<skill>] la guía dice que el caso del segundo marcador se reconoce por el prefijo second marker: en su id" "[$skill] falta: $m8"
  grep -qF -- "$m9" "$f"
  tap_check $? "[<skill>] la guía pide un caso que compruebe que existe el rc-file" "[$skill] falta: $m9"
  if [ "$skill" = review-pr ]; then
    m5='the case of the second marker among the failing cases'
    grep -qF -- "$m5" "$f"
    tap_check $? "[<skill>] review-pr marca como hallazgo el caso del segundo marcador entre los que fallan del rojo" "[$skill] falta: $m5"
  fi
done

# Los tests del kit cumplen la regla que exige el kit (#173): sin "|| r=1" ni "&& r=0" en test-agents.sh, y el bucle de tests anidados de test-init.sh sin trap - ERR.
# Los patrones usan [x] para no coincidir con su propio texto.
grep -q -e '|| r=[1]' -e '&& r=[0]' "$RAIZ/scripts/agents/test-agents.sh"
[ $? -eq 1 ]
tap_check $? "test-agents.sh no deja un programa a la izquierda de || o && para armar r"
grep -q 'ba[s]h "\$t" 2>&1) || c=' "$RAIZ/scripts/test-init.sh"
[ $? -eq 1 ]
tap_check $? "test-init.sh corre los tests anidados sin trap - ERR ni la forma || c="

tap_done
