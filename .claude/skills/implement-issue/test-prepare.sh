#!/usr/bin/env bash
# Tests de prepare.sh contra un remoto local y un gh falso (no usa GitHub).
# Uso: bash .claude/skills/implement-issue/test-prepare.sh
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
PREPARAR="$AQUI/prepare.sh"
TMP=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/test-prepare-XXXXXX")" && pwd -P)
# shellcheck source=/dev/null
. "$AQUI/../../../scripts/agents/tap.sh"
tap_begin "$0"
tap_at_exit "rm -rf \"\$TMP\""
# Uso: <condición>; tap_check $? "descripción"
es() { test "$@"; }

# gh falso: issues abiertos, sin bloqueos ni comentarios; sin épica salvo con $GH_ISSUES/parent-<n>.json. Registra cada llamada.
mkdir -p "$TMP/bin" "$TMP/issues"
export GH_LOG="$TMP/gh.log" GH_ISSUES="$TMP/issues"
cat >"$TMP/bin/gh" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$GH_LOG"
case "$*" in
  "repo view"*) echo o/r ;;
  "api user"*) if [ -n "${GH_APP:-}" ]; then echo "gh: Resource not accessible by integration (HTTP 403)" >&2; exit 1; fi; echo yo ;;
  api\ repos/o/r/issues/*/dependencies/*) echo '[]' ;;
  api\ repos/o/r/issues/*/parent*) n=${2%/parent}; n=${n##*/}
    if [ -f "$GH_ISSUES/parent-$n.json" ]; then cat "$GH_ISSUES/parent-$n.json"; else echo "gh: Not Found (HTTP 404)" >&2; exit 1; fi ;;
  api\ repos/o/r/issues/*/comments*) ;;
  api\ repos/o/r/issues/*) cat "$GH_ISSUES/${2##*/}.json" ;;
  "issue edit"*) if [ -n "${GH_EDIT_FALLA:-}" ]; then echo "gh falso: issue edit falla" >&2; exit 3; fi ;;
  "pr list"*) r=$(sed -E 's/.*--head ([^ ]+).*/\1/' <<<"$*"); [ -f "$GH_ISSUES/pr-${r//\//_}" ] && cat "$GH_ISSUES/pr-${r//\//_}" ;;
  *) echo "gh falso: $*" >&2; exit 1 ;;
esac
SH
chmod +x "$TMP/bin/gh"
# Aislado de la config de git de quien corre los tests (firma de commits, hooks globales…).
unset BK_HUMAN GH_APP   # que el entorno de quien corre los tests no cambie el resultado
out=""   # lo reasigna tap_run
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# Ningún git de la prueba corre gc ni mantenimiento automático (#224): ver scripts/agents/git-quiet.sh.
# shellcheck source=/dev/null
. "$AQUI/../../../scripts/agents/git-quiet.sh"
git_quiet_env
cfg=$(git -C "$TMP" config --list 2>/dev/null)
grep -qxF gc.auto=0 <<<"$cfg"; tap_check $? "los git de la prueba no corren gc automático"
grep -qxF maintenance.auto=false <<<"$cfg"; tap_check $? "los git de la prueba no corren mantenimiento automático"
export PATH="$TMP/bin:$PATH" BASE=main GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=t@t
issue() { # issue <n> <título>
  printf '{"state":"open","title":"%s","labels":[],"assignees":[],"html_url":"u","body":"cuerpo"}\n' "$2" >"$TMP/issues/$1.json"
}
issue 36 "Hacer algo"; issue 37 "Otra cosa"; issue 38 "Solo mirar"; issue 40 "Sin worktree"; issue 41 "Con lock"

git init -q --bare -b main "$TMP/remoto.git"
git clone -q "$TMP/remoto.git" "$TMP/proj" 2>/dev/null
(cd "$TMP/proj" && git switch -q -c main && echo base >README.md && git add README.md && git commit -qm base && git push -q origin main 2>/dev/null)
WT="$TMP/proj-wt"
asignado() { grep -q "^issue edit $1 .*--add-assignee yo\( \|$\)" "$GH_LOG"; }
worktrees() { git -C "$TMP/proj" worktree list | wc -l | tr -d ' '; }
# Cuántas veces se asignó el issue <n> (0 = nunca).
asignaciones() { grep -c "^issue edit $1 .*--add-assignee yo\( \|$\)" "$GH_LOG"; }

# 1. Issue nuevo: crea el worktree y la rama, y lo asigna. El checkout principal sucio no lo frena.
echo sucio >"$TMP/proj/sucio.txt"
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 36 --worktree 2>&1) || c=$?; tap_status "$c" 0
tap_check $c "--worktree con un issue nuevo termina bien aunque el checkout principal esté sucio"
es -d "$WT/develop"; tap_check $? "crea el worktree en ../<repo>-wt/develop (ADR-008)"
es "$(git -C "$WT/develop" branch --show-current 2>/dev/null)" = "claude/36-hacer-algo"; tap_check $? "el worktree está en la rama claude/<n>-<descripcion>"
grep -qx "Worktree: $WT/develop" <<<"$s"; tap_check $? "imprime la línea 'Worktree: <ruta>'"
grep -q "^New branch: claude/36-hacer-algo (from origin/main)" <<<"$s"; tap_check $? "dice que la rama es nueva y desde dónde sale"
asignado 36; tap_check $? "asigna el issue"
es "$(git -C "$TMP/proj" branch --show-current)" = main; tap_check $? "el checkout principal sigue en su rama"
rm -f "$TMP/proj/sucio.txt"

# 2. Worktree existente: lo retoma sin crear otro.
antes=$(worktrees)
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 36 --worktree 2>&1) || c=$?; tap_status "$c" 0
tap_check $c "--worktree con un worktree existente termina bien"
es "$(worktrees)" = "$antes"; tap_check $? "no crea otro worktree"
grep -q "^Existing branch: claude/36-hacer-algo (resuming)" <<<"$s"; tap_check $? "dice que retoma la rama"
grep -qx "Worktree: $WT/develop" <<<"$s"; tap_check $? "imprime la misma ruta al retomar"

# 2b. El árbol limpio se valida sobre el worktree.
{ echo x >"$WT/develop/pendiente.txt"; } 2>/dev/null
c=0; (trap - ERR; cd "$TMP/proj" && "$PREPARAR" 36 --worktree >/dev/null 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0; tap_check $? "falla si el worktree tiene cambios sin commitear"
rm -f "$WT/develop/pendiente.txt"

# 3. Rama en uso en otro worktree: falla con mensaje claro y no asigna.
git -C "$TMP/proj" worktree add -q -b claude/37-otra-cosa "$TMP/otro" origin/main 2>/dev/null
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 37 --worktree 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0; tap_check $? "falla si la rama está en otro worktree"
grep -q "another worktree.*$TMP/otro" <<<"$s"; tap_check $? "el mensaje dice en qué worktree está la rama"
! asignado 37; tap_check $? "no asigna si la rama está en otro worktree"
! [ -e "$WT/37" ]; tap_check $? "no crea el worktree si la rama está en otro"

# 4. --review no crea nada, en cualquier orden con --worktree.
for args in "--review --worktree" "--worktree --review"; do
  c=0
  # shellcheck disable=SC2086  # se separan a propósito
  s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 38 $args 2>&1) || c=$?; tap_status "$c" 0
  tap_check $c "<args> termina bien" "$args termina bien"
  ! [ -e "$WT/38" ] && ! git -C "$TMP/proj" show-ref -q --verify refs/heads/claude/38-solo-mirar; tap_check $? "<args> no crea worktree ni rama" "$args no crea worktree ni rama"
  grep -q "$WT/develop" <<<"$s"; tap_check $? "<args> muestra el worktree propuesto" "$args muestra el worktree propuesto"
done
! asignado 38; tap_check $? "--review no asigna"

# 5. Sin --worktree, como hoy: cambia la rama del checkout principal y no crea worktrees.
antes=$(worktrees)
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 40 2>&1) || c=$?; tap_status "$c" 0
tap_check $c "sin --worktree termina bien"
es "$(git -C "$TMP/proj" branch --show-current)" = claude/40-sin-worktree; tap_check $? "sin --worktree cambia la rama del checkout principal"
[ "$(worktrees)" = "$antes" ] && ! grep -q '^Worktree:' <<<"$s"; tap_check $? "sin --worktree no crea ni menciona worktrees"
tail -3 <<<"$s" | head -2 | paste -sd '|' - | grep -qx "New branch: claude/40-sin-worktree (from origin/main)|PR base: main"; tap_check $? "sin --worktree la salida termina con la rama y la base del PR"
git -C "$TMP/proj" switch -q main
echo sucio >"$TMP/proj/sucio.txt"
c=0; (trap - ERR; cd "$TMP/proj" && "$PREPARAR" 41 >/dev/null 2>&1) || c=$?; tap_status "$c" 1
[ "$c" -ne 0 ] && ! asignado 41; tap_check $? "sin --worktree, el checkout principal sucio sigue frenando"
rm -f "$TMP/proj/sucio.txt"

# 6. git fetch se reintenta si falla por un lock de .git.
cat >"$TMP/bin/git" <<SH
#!/usr/bin/env bash
if [ "\$1" = fetch ] && [ ! -e "$TMP/lock-ya" ]; then
  touch "$TMP/lock-ya"
  echo "fatal: Unable to create '$TMP/proj/.git/shallow.lock': File exists." >&2; exit 128
fi
exec $(command -v git) "\$@"
SH
chmod +x "$TMP/bin/git"
c=0; (trap - ERR; cd "$TMP/proj" && "$PREPARAR" 41 --worktree >/dev/null 2>&1) || c=$?; tap_status "$c" 0
tap_check $c "reintenta git fetch si falla por un lock"
rm -f "$TMP/bin/git"

# 7. Hallazgos de /code-review.
issue 42 "Huerfano"; issue 43 "Desde worktree"; issue 44 "Sin fetch"
(cd "$TMP/proj" && "$PREPARAR" 42 --worktree >/dev/null 2>&1)
rm -rf "$WT/develop"
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 42 --worktree 2>&1) || c=$?; tap_status "$c" 0
tap_check $c "retoma aunque la carpeta del worktree se haya borrado a mano"
es -d "$WT/develop"; tap_check $? "vuelve a crear la carpeta del worktree borrado"

c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 42 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0; tap_check $? "sin --worktree falla si la rama está en un worktree"
grep -q "another worktree" <<<"$s"; tap_check $? "sin --worktree dice en qué worktree está la rama"
es "$(grep -c "^issue edit 42 " "$GH_LOG")" -eq 2; tap_check $? "sin --worktree no asigna si la rama está en un worktree"

c=0; s=$(trap - ERR; cd "$TMP/otro" && "$PREPARAR" 43 --worktree 2>&1) || c=$?; tap_status "$c" 0
tap_check $c "--worktree funciona corriendo desde otro worktree"
grep -qx "Worktree: $WT/develop" <<<"$s"; tap_check $? "desde otro worktree, el nuevo va al lado del checkout principal"

c=0; (trap - ERR; cd "$TMP/proj" && "$PREPARAR" ../44 --worktree >/dev/null 2>&1) || c=$?; tap_status "$c" 64
es "$c" -eq 64 && ! grep -q 'issues/\.\.' "$GH_LOG"; tap_check $? "rechaza un número de issue inválido sin llamar a gh"

git -C "$TMP/proj" remote set-url origin "$TMP/no-existe.git"
c=0; (trap - ERR; cd "$TMP/proj" && "$PREPARAR" 44 --worktree >/dev/null 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0 && ! asignado 44; tap_check $? "con --worktree no asigna si no pudo crear el worktree"
git -C "$TMP/proj" remote set-url origin "$TMP/remoto.git"

# 8. Hallazgos de la revisión del PR #40.
issue 45 "Con config bloqueada"; issue 46 "Worktree bloqueado"
touch "$TMP/proj/.git/config.lock"
c=0; (trap - ERR; cd "$TMP/proj" && "$PREPARAR" 45 --worktree >/dev/null 2>&1) || c=$?; tap_status "$c" 0
rm -f "$TMP/proj/.git/config.lock"
tap_check $c "--worktree no necesita escribir .git/config (otro agente puede tenerlo bloqueado)"

git -C "$TMP/proj" worktree add -q -b claude/46-worktree-bloqueado "$TMP/bloqueado" origin/main 2>/dev/null
git -C "$TMP/proj" worktree lock "$TMP/bloqueado"; rm -rf "$TMP/bloqueado"
for args in "--worktree" ""; do
  # shellcheck disable=SC2086  # vacío a propósito
  c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 46 $args 2>&1) || c=$?; tap_status "$c" 1
  es "$c" -eq 1 && grep -q "CANNOT TAKE #46: .*locked" <<<"$s"; tap_check $? "<args>: un worktree bloqueado y sin carpeta da un error claro" "${args:-sin --worktree}: un worktree bloqueado y sin carpeta da un error claro"
done
! asignado 46; tap_check $? "no asigna si la rama está en un worktree bloqueado sin carpeta"

# 9. #41: se retoma la rama del issue aunque el título se haya editado.
issue 50 "Titulo viejo"
(cd "$TMP/proj" && "$PREPARAR" 50 >/dev/null 2>&1 && git commit -q --allow-empty -m trabajo && git switch -q main)
issue 50 "Titulo nuevo"
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 50 2>&1) || c=$?; tap_status "$c" 0
es "$c" -eq 0 && es "$(git -C "$TMP/proj" branch --show-current)" = claude/50-titulo-viejo \
  && ! git -C "$TMP/proj" show-ref -q --verify refs/heads/claude/50-titulo-nuevo && grep -q "^Existing branch: claude/50-titulo-viejo" <<<"$s"
tap_check $? "sin --worktree, con el título editado, retoma la rama existente y no crea otra"
git -C "$TMP/proj" switch -q main

issue 51 "Antes"
(cd "$TMP/proj" && "$PREPARAR" 51 --worktree >/dev/null 2>&1)
issue 51 "Despues"
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 51 --worktree 2>&1) || c=$?; tap_status "$c" 0
es "$c" -eq 0 && grep -qx "Worktree: $WT/develop" <<<"$s" && es "$(git -C "$WT/develop" branch --show-current)" = claude/51-antes
tap_check $? "con --worktree, con el título editado, retoma el worktree existente"

issue 52 "Dos ramas"
git -C "$TMP/proj" branch claude/52-una main; git -C "$TMP/proj" branch claude/52-otra main
for args in "--worktree" ""; do
  # shellcheck disable=SC2086  # vacío a propósito
  c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 52 $args 2>&1) || c=$?; tap_status "$c" 1
  es "$c" -eq 1 && grep -q "claude/52-una" <<<"$s" && grep -q "claude/52-otra" <<<"$s"
  tap_check $? "<args>: con dos ramas claude/<n>-*, falla y las lista" "${args:-sin --worktree}: con dos ramas claude/<n>-*, falla y las lista"
done
! asignado 52; tap_check $? "con dos ramas del issue no asigna"

issue 53 "Titulo distinto"
git clone -q "$TMP/remoto.git" "$TMP/otro-clon" 2>/dev/null
(cd "$TMP/otro-clon" && git switch -q -c claude/53-remota origin/main && git commit -q --allow-empty -m remota \
  && git push -q origin claude/53-remota && git switch -q -c claude/530-otra origin/main && git push -q origin claude/530-otra) 2>/dev/null
# #331: una rama del issue que solo está en origin no se retoma sola (la pudo empujar cualquiera con
# acceso y los hooks correrían sus scripts): falla y dice cómo traerla; una vez traída, se retoma.
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 53 --worktree 2>&1) || c=$?; tap_status "$c" 1
es "$c" -eq 1; tap_check $? "--worktree con una rama claude/<n>-* que solo está en origin falla"
es ! -e "$WT/53"; tap_check $? "--worktree con una rama que solo está en origin no crea el worktree"
es "$(asignaciones 53)" = 0; tap_check $? "--worktree con una rama que solo está en origin no asigna"
grep -qF "git fetch origin claude/53-remota:claude/53-remota && git log -p origin/main..claude/53-remota" <<<"$s"
tap_check $? "--worktree con una rama que solo está en origin dice cómo traerla y mirar sus commits"
es "$(grep -c "claude/530" <<<"$s")" = 0; tap_check $? "claude/<n>0-* en origin no es del issue <n>"

# 10. Hallazgos de /code-review de #41.
issue 54 "Solo remota sin worktree"
(cd "$TMP/otro-clon" && git switch -q -c claude/54-remota origin/main && git commit -q --allow-empty -m r54 \
  && git push -q origin claude/54-remota) 2>/dev/null
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 54 2>&1) || c=$?; tap_status "$c" 1
es "$c" -eq 1; tap_check $? "sin --worktree, una rama que solo está en origin falla"
es "$(git -C "$TMP/proj" branch --show-current)" = main; tap_check $? "sin --worktree, con una rama que solo está en origin no cambia de rama"
es -z "$(git -C "$TMP/proj" for-each-ref refs/heads/claude/54-remota)"; tap_check $? "sin --worktree, con una rama que solo está en origin no la crea local"
es "$(asignaciones 54)" = 0; tap_check $? "sin --worktree, con una rama que solo está en origin no asigna"
grep -qF "git fetch origin claude/54-remota:claude/54-remota" <<<"$s"; tap_check $? "sin --worktree, dice cómo traerla"
git -C "$TMP/proj" switch -q main

# Traída a mano (git fetch origin <b>:<b>, lo que imprime el error), se retoma como local.
issue 58 "Traida con worktree"; issue 59 "Traida sin worktree"
(cd "$TMP/otro-clon" && git switch -q -c claude/58-remota origin/main && git commit -q --allow-empty -m r58 \
  && git push -q origin claude/58-remota && git switch -q -c claude/59-remota origin/main \
  && git commit -q --allow-empty -m r59 && git push -q origin claude/59-remota) 2>/dev/null
git -C "$TMP/proj" fetch -q origin claude/58-remota:claude/58-remota claude/59-remota:claude/59-remota
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 58 --worktree 2>&1) || c=$?; tap_status "$c" 0
es "$(git -C "$WT/58" branch --show-current 2>/dev/null)" = claude/58-remota; tap_check $? "--worktree, con la rama traída a mano, la retoma"
es "$(git -C "$WT/58" log -1 --format=%s 2>/dev/null)" = r58; tap_check $? "--worktree, con la rama traída a mano, la retoma con sus commits"
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 59 2>&1) || c=$?; tap_status "$c" 0
es "$(git -C "$TMP/proj" branch --show-current)" = claude/59-remota; tap_check $? "sin --worktree, con la rama traída a mano, la retoma"
es "$(git -C "$TMP/proj" log -1 --format=%s)" = r59; tap_check $? "sin --worktree, con la rama traída a mano, la retoma con sus commits"
git -C "$TMP/proj" switch -q main

# El nombre lo elige quien empujó la rama y la persona pega el comando: va escapado.
issue 95 "Nombre hostil"
# shellcheck disable=SC2016  # el ${IFS} va literal en el nombre de la rama: es lo que se prueba
hostil='claude/95-a;touch${IFS}pwned'
(cd "$TMP/otro-clon" && git switch -q -c "$hostil" origin/main && git push -q origin "$hostil") 2>/dev/null
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 95 2>&1) || c=$?; tap_status "$c" 1
grep -qF 'git fetch origin claude/95-a\;touch\$\{IFS\}pwned:claude/95-a\;touch\$\{IFS\}pwned &&' <<<"$s"
tap_check $? "el comando para traer una rama con ; o signos de shell en el nombre la escapa"

# --name tampoco la retoma sola: los nombres se adivinan (segunda, pr-2) y alguien pudo empujarla antes.
issue 57 "Por nombre"
(cd "$TMP/otro-clon" && git switch -q -c claude/57-segunda origin/main && git commit -q --allow-empty -m r57 \
  && git push -q origin claude/57-segunda) 2>/dev/null
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 57 --worktree --name segunda 2>&1) || c=$?; tap_status "$c" 1
es "$c" -eq 1; tap_check $? "--name con una rama que solo está en origin falla"
es ! -e "$WT/57-segunda"; tap_check $? "--name con una rama que solo está en origin no crea el worktree"
es "$(asignaciones 57)" = 0; tap_check $? "--name con una rama que solo está en origin no asigna"
grep -qF "git fetch origin claude/57-segunda:claude/57-segunda && git log -p origin/main..claude/57-segunda" <<<"$s"
tap_check $? "--name con una rama que solo está en origin dice cómo traerla"
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 57 --name segunda 2>&1) || c=$?; tap_status "$c" 1
es "$c" -eq 1 && es "$(git -C "$TMP/proj" branch --show-current)" = main \
  && es -z "$(git -C "$TMP/proj" for-each-ref refs/heads/claude/57-segunda)"
tap_check $? "sin --worktree, --name con una rama que solo está en origin falla sin cambiar de rama"
git -C "$TMP/proj" switch -q main

issue 55 "Reabierto"
(cd "$TMP/otro-clon" && git switch -q -c claude/55-vieja origin/main && git push -q origin claude/55-vieja) 2>/dev/null
echo MERGED >"$TMP/issues/pr-claude_55-vieja"
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 55 --worktree 2>&1) || c=$?; tap_status "$c" 0
es "$c" -eq 0 && es "$(git -C "$WT/develop" branch --show-current)" = claude/55-reabierto
tap_check $? "una rama cuyo PR ya se mergeó o cerró no se retoma: el issue reabierto arranca una nueva"

issue 56 "Sin remoto"
git -C "$TMP/proj" remote set-url origin "$TMP/no-existe.git"
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" 56 2>&1) || c=$?; tap_status "$c" 1
git -C "$TMP/proj" remote set-url origin "$TMP/remoto.git"
es "$c" -ne 0 && ! asignado 56 && ! git -C "$TMP/proj" show-ref -q --verify refs/heads/claude/56-sin-remoto
tap_check $? "si no puede consultar las ramas de origin, falla sin asignar ni crear una rama nueva"

# Plantilla sin inicializar (BASE=<BASE_BRANCH>) y sin BASE: usa la rama por defecto del remoto y avisa.
# Después del init la base ya está configurada (puede ser develop, que este remoto no tiene) y estos
# casos no aplican. El init reemplaza el primer marcador; el segundo está partido para que no lo toque.
# shellcheck disable=SC2050  # constante hasta que el init la cambia
if [ "<BASE_BRANCH>" = "<BASE_""BRANCH>" ]; then
  issue 47 "Sin base"
  git -C "$TMP/remoto.git" symbolic-ref HEAD refs/heads/main
  git -C "$TMP/proj" remote set-head origin -d 2>/dev/null
  c=0; s=$(trap - ERR; cd "$TMP/proj" && env -u BASE "$PREPARAR" 47 --worktree 2>&1) || c=$?; tap_status "$c" 0
  tap_check $c "sin BASE, en la plantilla sin inicializar, toma el issue igual"
  grep -q "^New branch: claude/47-sin-base (from origin/main)" <<<"$s"; tap_check $? "sin BASE usa la rama por defecto del remoto"
  grep -qi "warning.*main" <<<"$s"; tap_check $? "sin BASE avisa qué base usó"
fi

# --help explica --worktree (salió de implement-issue/SKILL.md) sin tocar GitHub ni el repo.
: >"$GH_LOG"
c=0; s=$(trap - ERR; cd "$TMP/proj" && "$PREPARAR" --help 2>&1) || c=$?; tap_status "$c" 0
tap_check $c "--help termina bien"
grep -q "git worktree remove" <<<"$s" && grep -q "fails without assigning" <<<"$s" && grep -q "git -C" <<<"$s"; tap_check $? "--help explica cómo trabajar en el worktree"
! [ -s "$GH_LOG" ]; tap_check $? "--help no llama a gh"

# BK_HUMAN (#231): quien lanzó al agente es la persona responsable, aunque el token sea de otra identidad.
issue 60 "Con persona responsable"
cd "$TMP/proj" || exit 2
export BK_HUMAN=lautioliver
tap_run out 0 "$PREPARAR" 60 --worktree
tap_check $? "BK_HUMAN: toma el issue con la persona definida"
grep -q "^issue edit 60 .*--add-assignee lautioliver\( \|$\)" "$GH_LOG"; tap_check $? "BK_HUMAN: asigna el issue a esa persona y no a @me"
grep -qx "Assigned to @lautioliver." <<<"$out"; tap_check $? "BK_HUMAN: dice a quién asignó"
unset BK_HUMAN


# Token de GitHub App (gh api user da 403), con y sin BK_HUMAN.
issue 61 "App con persona"; issue 62 "App sin persona"; issue 63 "Ya es de la persona"
printf '{"state":"open","title":"Ya es de la persona","labels":[],"assignees":[{"login":"lautioliver"}],"html_url":"u","body":"b"}\n' >"$TMP/issues/63.json"
export GH_APP=1 BK_HUMAN=lautioliver
tap_run out 0 "$PREPARAR" 61 --worktree
tap_check $? "token de App con BK_HUMAN: toma el issue"
grep -q "^issue edit 61 .*--add-assignee lautioliver\( \|$\)" "$GH_LOG"; tap_check $? "token de App con BK_HUMAN: asigna a la persona"
tap_run out 0 "$PREPARAR" 63 --worktree
tap_check $? "un issue asignado a BK_HUMAN no se ve como de otro"
unset BK_HUMAN
c=0; s=$(trap - ERR; "$PREPARAR" 62 --worktree 2>&1) || c=$?; tap_status "$c" 64
grep -q "BK_HUMAN" <<<"$s"; tap_check $? "token de App sin BK_HUMAN: el mensaje nombra la variable que falta"
grep -q "Resource not accessible" <<<"$s"; tap_check $? "token de App sin BK_HUMAN: muestra el error de gh junto al mensaje"
! grep -q "^issue edit 62" "$GH_LOG"; tap_check $? "token de App sin BK_HUMAN: no asigna"
! git -C "$TMP/proj" show-ref -q --verify refs/heads/claude/62-app-sin-persona; tap_check $? "token de App sin BK_HUMAN: no crea la rama"
unset GH_APP
tap_run out 0 "$PREPARAR" 62 --worktree
tap_check $? "token de usuario sin BK_HUMAN: se comporta como siempre"
grep -qx "Assigned to @yo." <<<"$out"; tap_check $? "token de usuario sin BK_HUMAN: asigna al usuario del token"

# BK_HUMAN normalizado (#231, review de #234): sin @ inicial y en minúsculas, como los logins de GitHub.
issue 64 "Persona con arroba y mayusculas"
: >"$GH_LOG"
export BK_HUMAN=@LautiOliver
tap_run out 0 "$PREPARAR" 64 --worktree
tap_check $? "BK_HUMAN con @ y mayúsculas: toma el issue"
grep -q "^issue edit 64 .*--add-assignee lautioliver\( \|$\)" "$GH_LOG"; tap_check $? "BK_HUMAN con @ y mayúsculas: asigna el login normalizado"
grep -qx "Assigned to @lautioliver." <<<"$out"; tap_check $? "BK_HUMAN con @ y mayúsculas: dice el login normalizado"
unset BK_HUMAN

# --help documenta BK_HUMAN.
tap_run out 0 "$PREPARAR" --help
grep -q "BK_HUMAN" <<<"$out"; tap_check $? "--help documenta BK_HUMAN"

# Un issue asignado a lautioliver lo toma BK_HUMAN=@LautiOliver (no se ve como de otro).
issue 65 "Ya es de la persona con arroba"
printf '{"state":"open","title":"Ya es de la persona con arroba","labels":[],"assignees":[{"login":"lautioliver"}],"html_url":"u","body":"b"}\n' >"$TMP/issues/65.json"
export BK_HUMAN=@LautiOliver
tap_run out 0 "$PREPARAR" 65 --worktree
tap_check $? "BK_HUMAN con @ y mayúsculas: un issue de esa persona no se ve como de otro"
unset BK_HUMAN

# BK_HUMAN que no es un login válido: corta con 64 antes de tocar nada.
issue 66 "Persona invalida"
export BK_HUMAN=@
c=0; s=$(trap - ERR; "$PREPARAR" 66 --worktree 2>&1) || c=$?; tap_status "$c" 64
grep -q "not a valid GitHub login" <<<"$s"; tap_check $? "BK_HUMAN inválido: dice que no es un login"
! git -C "$TMP/proj" show-ref -q --verify refs/heads/claude/66-persona-invalida; tap_check $? "BK_HUMAN inválido: no crea la rama"
unset BK_HUMAN

# #267: --worktree toma un candado en el directorio git del worktree (worktree-lock.sh) y retoma el de un dueño muerto.
issue 70 "Con candado"
sleep 300 &
DUENIO=$!
sleep 0 &
MUERTO=$!
wait "$MUERTO"
tap_at_exit "kill $DUENIO 2>/dev/null; rm -rf \"\$TMP\""
# develop/ es compartido (ADR-008): se borra el candado que dejaron las corridas de arriba, de otro dueño.
GD=$(git -C "$WT/develop" rev-parse --absolute-git-dir)
rm -f "$GD/agent-lock"
export WORKTREE_LOCK_PID=$DUENIO WORKTREE_LOCK_AGENT=agente-prepare
tap_run out 0 "$PREPARAR" 70 --worktree
es -f "$GD/agent-lock"; tap_check $? "--worktree escribe el candado del worktree"
lk=""; if [ -f "$GD/agent-lock" ]; then lk=$(cat "$GD/agent-lock"); fi
grep -qx "pid=$DUENIO" <<<"$lk"; tap_check $? "el candado guarda el pid del agente que lo tomó"
grep -qx "agent=agente-prepare" <<<"$lk"; tap_check $? "el candado guarda el nombre del agente"
n=$(git -C "$WT/develop" status --porcelain | wc -l | tr -d ' ')
es "$n" = 0; tap_check $? "el candado no ensucia el worktree"
printf 'pid=%s\nstart=Thu Jan  1 00:00:00 1970\nagent=agente-viejo\nsince=2026-01-01T00:00:00Z\n' "$MUERTO" >"$GD/agent-lock"
tap_run out 0 "$PREPARAR" 70 --worktree
lk=""; if [ -f "$GD/agent-lock" ]; then lk=$(cat "$GD/agent-lock"); fi
grep -qx "agent=agente-prepare" <<<"$lk"; tap_check $? "con un candado de un dueño muerto, retoma el worktree y lo reemplaza"
unset WORKTREE_LOCK_PID WORKTREE_LOCK_AGENT

# Otro agente vivo tiene el worktree: prepare.sh se niega, dice quién lo tiene y no pisa el candado.
printf 'pid=%s\nstart=%s\nagent=agente-ajeno\nsince=2026-01-01T00:00:00Z\n' "$DUENIO" "$(TZ=UTC LC_ALL=C ps -o lstart= -p "$DUENIO" | sed 's/^ *//; s/ *$//')" >"$GD/agent-lock"
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-intruso
c=0; s=$(trap - ERR; "$PREPARAR" 70 --worktree 2>&1) || c=$?; tap_status "$c" 1
es "$c" -ne 0; tap_check $? "un worktree con dueño vivo ajeno: prepare.sh se niega"
grep -q "in use.*agente-ajeno" <<<"$s"; tap_check $? "el mensaje dice que el worktree está en uso y por quién"
lk=$(cat "$GD/agent-lock")
grep -qx "agent=agente-ajeno" <<<"$lk"; tap_check $? "el candado del dueño vivo no se pisa"
unset WORKTREE_LOCK_PID WORKTREE_LOCK_AGENT

# Si prepare.sh falla después de tomar el candado (acá, al asignar), lo suelta: el worktree no queda tomado
# por un agente que no arrancó. Un candado que ya era suyo antes de correrlo (lo renovó) no se suelta.
issue 71 "Falla al asignar"
rm -f "$GD/agent-lock"
export WORKTREE_LOCK_PID=$DUENIO WORKTREE_LOCK_AGENT=agente-falla GH_EDIT_FALLA=1
tap_run out 3 "$PREPARAR" 71 --worktree
GD71=$(git -C "$WT/develop" rev-parse --absolute-git-dir 2>/dev/null)
es "$(git -C "$WT/develop" branch --show-current)" = claude/71-falla-al-asignar; tap_check $? "falla al asignar: develop/ quedó en la rama del issue"
es ! -e "$GD71/agent-lock"; tap_check $? "falla después de tomar el candado: prepare.sh lo suelta"
printf 'pid=%s\nstart=%s\nagent=agente-falla\nsince=2026-01-01T00:00:00Z\n' "$DUENIO" "$(TZ=UTC LC_ALL=C ps -o lstart= -p "$DUENIO" | sed 's/^ *//; s/ *$//')" >"$GD71/agent-lock"
tap_run out 3 "$PREPARAR" 71 --worktree
es -f "$GD71/agent-lock"; tap_check $? "falla con un candado que ya era suyo: no lo suelta"
unset WORKTREE_LOCK_PID WORKTREE_LOCK_AGENT GH_EDIT_FALLA
rm -f "$GD71/agent-lock"   # el de agente-falla (vivo): las corridas de abajo, de otro dueño, usan develop/

# #330: ramas claude/<type>/<n>-<desc> con "agent_branch_type" (o AGENT_BRANCH_TYPE), --name y los dos formatos.
# Corre en "$TMP/proj" (el cd de arriba): cada prepare.sh va por tap_run, y lo que se compara es su salida.
issue_t() { # issue_t <n> <título> <label>
  printf '{"state":"open","title":"%s","labels":[{"name":"%s"}],"assignees":[],"html_url":"u","body":"cuerpo"}\n' "$2" "$3" >"$TMP/issues/$1.json"
}
rama_de() { sed -n 's/^New branch: \([^ ]*\).*/\1/p; s/^Existing branch: \([^ ]*\).*/\1/p; s/.*Proposed branch: \([^,)]*\).*/\1/p' <<<"$1" | head -1; }
issue_t 80 "Show past events of the org that finished" "type:bug"; issue_t 81 "Audit checkout: order detail says delivered" "type:audit"
issue_t 82 "Add the back side to the ticket design" "type:feature"; issue 83 "Make something"
issue_t 84 "Share error texts between the panel and the app" "type:task"
issue_t 85 "Rename every agent branch to carry its type before merging anything" "type:docs"
tap_run out 0 "$PREPARAR" 82 --review
es "$(rama_de "$out")" = "claude/82-add-the-back-side-to-the-ticket-design"; tap_check $? "sin la opción, la rama no lleva el tipo ni se poda (como siempre)"
export AGENT_BRANCH_TYPE=1
tap_run out 0 "$PREPARAR" 80 --review
es "$(rama_de "$out")" = "claude/fix/80-show-past-events-org-finished"; tap_check $? "con la opción, type:bug va como fix/ y conserva el verbo (puede ser el síntoma), sin relleno"
tap_run out 0 "$PREPARAR" 81 --review
es "$(rama_de "$out")" = "claude/audit/81-order-detail-says-delivered"; tap_check $? "una auditoría saca el prefijo 'Audit <área>:'"
tap_run out 0 "$PREPARAR" 82 --review
es "$(rama_de "$out")" = "claude/feat/82-back-side-ticket-design"; tap_check $? "type:feature va como feat/, sin el verbo inicial ni relleno"
tap_run out 0 "$PREPARAR" 83 --review
es "$(rama_de "$out")" = "claude/83-something"; tap_check $? "un issue sin type: no lleva tipo"
tap_run out 0 "$PREPARAR" 84 --review
es "$(rama_de "$out")" = "claude/chore/84-error-texts-panel-app"; tap_check $? "type:task va como chore/; 'between' y 'the' son relleno"
tap_run out 0 "$PREPARAR" 85 --review
es "$(rama_de "$out")" = "claude/docs/85-every-agent-branch-carry-its"; tap_check $? "la descripción llega a 30 caracteres sin cortar palabras"
export AGENT_BRANCH_TYPE=0
tap_run out 0 "$PREPARAR" 82 --review
es "$(rama_de "$out")" = "claude/82-add-the-back-side-to-the-ticket-design"; tap_check $? "AGENT_BRANCH_TYPE=0 apaga la opción"
unset AGENT_BRANCH_TYPE
# Desde .agent-kit.json, con el idioma de la instalación.
issue_t 86 "Mostrar error 409: idempotency en checkout" "type:feature"; issue_t 87 "PR 1 mergeado" "type:feature"
printf '{"language": "es", "agent_branch_type": true}\n' >"$TMP/proj/.agent-kit.json"
tap_run out 0 "$PREPARAR" 86 --review
es "$(rama_de "$out")" = "claude/feat/86-error-409-idempotency-checkout"; tap_check $? "con agent_branch_type en .agent-kit.json y language es, saca el verbo y el relleno en español"
tap_run out 0 "$PREPARAR" 87 --review
es "$(rama_de "$out")" = "claude/feat/87-pr-1-mergeado"; tap_check $? "en español solo saca la primera palabra si es un verbo (-ar/-er/-ir)"
printf '{"language": "es"}\n' >"$TMP/proj/.agent-kit.json"
tap_run out 0 "$PREPARAR" 87 --review
es "$(rama_de "$out")" = "claude/87-pr-1-mergeado"; tap_check $? "sin agent_branch_type en .agent-kit.json, la rama no lleva el tipo"
rm -f "$TMP/proj/.agent-kit.json"
# Una rama del issue en cualquier formato se retoma, con la opción o sin ella.
export AGENT_BRANCH_TYPE=1
issue_t 89 "Old branch" "type:bug"; git -C "$TMP/proj" branch claude/89-vieja main
tap_run out 0 "$PREPARAR" 89 --review
es "$(rama_de "$out")" = "claude/89-vieja"; tap_check $? "con la opción, retoma una rama del issue en el formato claude/<n>-…"
unset AGENT_BRANCH_TYPE
issue 90 "Typed branch"; git -C "$TMP/proj" branch claude/fix/90-con-tipo main
tap_run out 0 "$PREPARAR" 90 --review
es "$(rama_de "$out")" = "claude/fix/90-con-tipo"; tap_check $? "sin la opción, retoma una rama del issue en el formato claude/<type>/<n>-…"
git -C "$TMP/otro-clon" switch -q -c claude/feat/92-remota origin/main
git -C "$TMP/otro-clon" commit -q --allow-empty -m r92
git -C "$TMP/otro-clon" push -q origin claude/feat/92-remota 2>/dev/null
issue 92 "Remote typed"
tap_run out 0 "$PREPARAR" 92 --review
es "$(rama_de "$out")" = "claude/feat/92-remota"; tap_check $? "encuentra en origin una rama claude/<type>/<n>-…"
grep -qF "git fetch origin claude/feat/92-remota:claude/feat/92-remota" <<<"$out"; tap_check $? "--review avisa que la rama solo está en origin y cómo traerla, sin fallar"
git -C "$TMP/proj" branch claude/fix/920-otra main
tap_run out 0 "$PREPARAR" 92 --review
es "$(rama_de "$out")" = "claude/feat/92-remota"; tap_check $? "claude/<type>/<n>0-… no es del issue <n>"
# --name: otra rama para el issue (el PR 2), aunque tenga una.
issue 91 "Two formats"; git -C "$TMP/proj" branch claude/91-una main
# Con una rama en cada formato no sabe cuál retomar (sale con 1, como cualquier otro "CANNOT TAKE").
git -C "$TMP/proj" branch claude/feat/91-otra main
c=0; s=$(trap - ERR; "$PREPARAR" 91 --worktree 2>&1) || c=$?; tap_status "$c" 1
grep -q "claude/91-una" <<<"$s"; tap_check $? "con una rama en cada formato, falla y nombra la de claude/<n>-…"
grep -q "claude/feat/91-otra" <<<"$s"; tap_check $? "con una rama en cada formato, nombra la de claude/<type>/<n>-…"
! asignado 91; tap_check $? "con una rama en cada formato, no asigna"
tap_run out 0 "$PREPARAR" 91 --worktree --name "Segunda parte"
es "$TAP_RC" -eq 0; tap_check $? "--name crea su rama aunque el issue tenga otra"
wl=""   # lo reasigna tap_run
tap_run wl 0 git -C "$TMP/proj" worktree list --porcelain
grep -qx "worktree $WT/91-segunda-parte" <<<"$wl"; tap_check $? "--name pone su worktree en ../<repo>-wt/<n>-<desc>"
grep -qx "branch refs/heads/claude/91-segunda-parte" <<<"$wl"; tap_check $? "--name nombra la rama claude/<n>-<desc>"
export AGENT_BRANCH_TYPE=1
tap_run out 0 "$PREPARAR" 80 --review --name=segunda
es "$(rama_de "$out")" = "claude/fix/80-segunda"; tap_check $? "--name=<desc> con la opción lleva el tipo y no poda la descripción"
unset AGENT_BRANCH_TYPE
issue 93 "Con worktree"
tap_run out 0 "$PREPARAR" 93 --worktree
tap_run out 0 "$PREPARAR" 93 --worktree --name "con worktree"
es "$TAP_RC" -eq 0; tap_check $? "--worktree --name con la rama ya en un worktree de ../<repo>-wt/ termina bien"
grep -qx "Worktree: $WT/develop" <<<"$out"; tap_check $? "--worktree --name con la rama que ya está en develop/ la retoma ahí"
es ! -e "$WT/93-con-worktree"; tap_check $? "--worktree --name con la rama ya en un worktree de ../<repo>-wt/ no crea otro worktree"
# --name con una rama cuyo PR ya se mergeó o cerró: igual que sin --name, no se retoma; como el nombre es fijo, falla y pide otro.
issue 94 "Nombre usado"; git -C "$TMP/proj" branch claude/94-segunda main
echo MERGED >"$TMP/issues/pr-claude_94-segunda"
tap_run out 1 "$PREPARAR" 94 --name segunda
es "$TAP_RC" -eq 1; tap_check $? "--name con una rama cuyo PR ya se mergeó o cerró falla"
grep -q -- "--name" <<<"$out"; tap_check $? "--name con una rama cuyo PR ya se mergeó o cerró pide otro nombre"
! asignado 94; tap_check $? "--name con una rama cuyo PR ya se mergeó o cerró no asigna"
tap_run out 64 "$PREPARAR" 80 --name
es "$TAP_RC" -eq 64; tap_check $? "--name sin valor: uso inválido (64)"
tap_run out 64 "$PREPARAR" 80 --name --worktree
es "$TAP_RC" -eq 64; tap_check $? "--name seguido de otra opción: uso inválido (64)"
tap_run out 64 "$PREPARAR" 80 --name '!!!'
es "$TAP_RC" -eq 64; tap_check $? "--name sin letras ni números: uso inválido (64)"

# ADR-008 (#376): --worktree usa develop/ (issues sueltas y hotfix) y <N>/ (sub-issues de la épica #N); --test crea
# <N>-test/ desde la épica y --done devuelve develop/ a HEAD suelto. En un proyecto aparte, con su propio <repo>-wt/.
git init -q --bare -b main "$TMP/r8.git"
git clone -q "$TMP/r8.git" "$TMP/p8" 2>/dev/null
git -C "$TMP/p8" switch -q -c main
echo base >"$TMP/p8/README.md"
git -C "$TMP/p8" add README.md
git -C "$TMP/p8" commit -qm base
git -C "$TMP/p8" push -q origin main 2>/dev/null
git -C "$TMP/p8" commit -q --allow-empty -m "solo en develop"
git -C "$TMP/p8" push -q origin HEAD:develop 2>/dev/null
git -C "$TMP/p8" reset -q --hard origin/main
W8="$TMP/p8-wt"
# wt_campo <ruta> <branch|HEAD>: la rama ("(detached)" si no tiene) o el HEAD del worktree <ruta>, leídos del checkout
# principal, que existe siempre ("" si <ruta> no es un worktree).
wt_campo() {
  git -C "$TMP/p8" worktree list --porcelain | awk -v w="worktree $1" -v k="$2" '
    $0 == w {f = 1; next}
    f && $0 == "" {exit}
    f && k == "branch" && $1 == "branch" {sub("^refs/heads/", "", $2); print $2; exit}
    f && k == "branch" && $1 == "detached" {print "(detached)"; exit}
    f && k == "HEAD" && $1 == "HEAD" {print $2; exit}'
}
nota=""; punta=""   # los reasigna tap_run
asignaciones() { awk -v n="$1" '$1 == "issue" && $2 == "edit" && $3 == n {c++} END {print c + 0}' "$GH_LOG"; }
# La nota del worktree de test: <directorio git del worktree>/source-worktree ("" si falta algo).
NOTA_PY='import os, sys
w = sys.argv[1]
try:
    g = open(os.path.join(w, ".git")).read().split("gitdir:", 1)[1].strip()
    print(open(os.path.join(w, g, "source-worktree")).read().strip())
except Exception:
    print("")'
sleep 600 &
P8A=$!
sleep 600 &
P8B=$!
tap_at_exit "kill $DUENIO $P8A $P8B 2>/dev/null; rm -rf \"\$TMP\""
export WORKTREE_LOCK_PID=$P8A WORKTREE_LOCK_AGENT=sesion-uno
issue 300 "Suelta"; issue 301 "Con develop"; issue 302 "Arreglo urgente"; issue 303 "Otra sesion"; issue 304 "Con cambios"
issue 310 "Primera parte"; issue 311 "Segunda parte"
printf '{"number":309,"title":"Epica"}\n' >"$TMP/issues/parent-310.json"
printf '{"number":309,"title":"Epica"}\n' >"$TMP/issues/parent-311.json"
cd "$TMP/p8" || exit 2

# Issue suelta con base main: develop/, rama desde origin/main y PR a main.
tap_run out 0 "$PREPARAR" 300 --worktree
grep -qx "Worktree: $W8/develop" <<<"$out"; tap_check $? "adr-008: una issue suelta va a <repo>-wt/develop"
es "$(wt_campo "$W8/develop" branch)" = claude/300-suelta; tap_check $? "adr-008: develop/ queda en la rama de la issue suelta"
grep -qx "PR base: main" <<<"$out"; tap_check $? "adr-008: con base main, dice que el PR va a main"
es ! -e "$W8/300"; tap_check $? "adr-008: una issue suelta no crea <repo>-wt/<n>"

# Issue suelta con base develop: el mismo develop/, la rama sale de origin/develop y el PR va a develop.
export BASE=develop
tap_run out 0 "$PREPARAR" 301 --worktree
grep -qx "Worktree: $W8/develop" <<<"$out"; tap_check $? "adr-008: con base develop, la issue suelta va al mismo develop/"
grep -q "^New branch: claude/301-con-develop (from origin/develop)" <<<"$out"; tap_check $? "adr-008: con base develop, la rama sale de origin/develop"
grep -qx "PR base: develop" <<<"$out"; tap_check $? "adr-008: con base develop, dice que el PR va a develop"
es "$(wt_campo "$W8/develop" branch)" = claude/301-con-develop; tap_check $? "adr-008: develop/ pasa a la rama de la issue siguiente"

# Hotfix: en develop/, rama claude/hotfix/<n>-<desc> desde origin/main y PR a main, aunque la base sea develop.
tap_run out 0 "$PREPARAR" 302 --worktree --hotfix
grep -qx "Worktree: $W8/develop" <<<"$out"; tap_check $? "adr-008: un hotfix va a develop/"
grep -q "^New branch: claude/hotfix/302-arreglo-urgente (from origin/main)" <<<"$out"; tap_check $? "adr-008: un hotfix sale de origin/main con rama claude/hotfix/<n>-<desc>"
grep -qx "PR base: main" <<<"$out"; tap_check $? "adr-008: el PR de un hotfix va a main aunque la base sea develop"

# Una segunda sesión en develop/ falla con aviso, dice quién lo tiene y no toca nada.
export WORKTREE_LOCK_PID=$P8B WORKTREE_LOCK_AGENT=sesion-dos
tap_run out 75 "$PREPARAR" 303 --worktree
es "$TAP_RC" -eq 75; tap_check $? "adr-008: una segunda sesión en develop/ falla con 75"
grep -q "in use.*sesion-uno" <<<"$out"; tap_check $? "adr-008: el aviso de la segunda sesión dice quién tiene develop/"
es "$(wt_campo "$W8/develop" branch)" = claude/hotfix/302-arreglo-urgente; tap_check $? "adr-008: la segunda sesión no cambia la rama de develop/"
es "$(asignaciones 303)" -eq 0; tap_check $? "adr-008: la segunda sesión no asigna el issue"
export WORKTREE_LOCK_PID=$P8A WORKTREE_LOCK_AGENT=sesion-uno

# develop/ con cambios sin commitear de la issue anterior: no se cambia de rama.
mkdir -p "$W8/develop"
echo pendiente >"$W8/develop/pendiente.txt"
tap_run out 75 "$PREPARAR" 304 --worktree
es "$TAP_RC" -eq 75; tap_check $? "adr-008: develop/ con cambios sin commitear falla con 75"
es "$(wt_campo "$W8/develop" branch)" = claude/hotfix/302-arreglo-urgente; tap_check $? "adr-008: con cambios sin commitear, develop/ sigue en su rama"
es "$(asignaciones 304)" -eq 0; tap_check $? "adr-008: con develop/ sucio no asigna el issue"
rm -f "$W8/develop/pendiente.txt"
export BASE=main

# Sub-issues de la épica #309: los dos en <repo>-wt/309, en serie.
tap_run out 0 "$PREPARAR" 310 --worktree
grep -qx "Worktree: $W8/309" <<<"$out"; tap_check $? "adr-008: un sub-issue de la épica #N va a <repo>-wt/<N>"
tap_run out 0 "$PREPARAR" 311 --worktree
grep -qx "Worktree: $W8/309" <<<"$out"; tap_check $? "adr-008: otro sub-issue de la misma épica va al mismo <repo>-wt/<N>"
es "$(wt_campo "$W8/309" branch)" = claude/311-segunda-parte; tap_check $? "adr-008: <N>/ pasa a la rama del sub-issue siguiente"
es ! -e "$W8/310"; tap_check $? "adr-008: un sub-issue no crea <repo>-wt/<n>"

# --name test no puede dar <n>-test, el nombre del worktree de test.
tap_run out 64 "$PREPARAR" 300 --worktree --name test
es "$TAP_RC" -eq 64; tap_check $? "adr-008: --worktree --name test es uso inválido (64)"
es ! -e "$W8/300-test"; tap_check $? "adr-008: --worktree --name test no crea <n>-test"

# --test: solo desde <repo>-wt/<N>/; crea <N>-test/ con HEAD suelto en la punta de la épica y anota de cuál salió.
tap_run out 64 "$PREPARAR" --test
es "$TAP_RC" -eq 64; tap_check $? "adr-008: --test fuera del worktree de una épica es uso inválido (64)"
grep -q "epic" <<<"$out"; tap_check $? "adr-008: --test fuera de una épica dice que se corre desde el worktree de la épica"
mkdir -p "$W8/309"
cd "$W8/309" || exit 2
tap_run out 0 "$PREPARAR" --test
grep -qx "Test worktree: $W8/309-test" <<<"$out"; tap_check $? "adr-008: --test imprime la línea 'Test worktree: <ruta>'"
es "$(wt_campo "$W8/309-test" branch)" = "(detached)"; tap_check $? "adr-008: <N>-test/ queda con HEAD suelto"
es "$(wt_campo "$W8/309-test" HEAD)" = "$(git -C "$TMP/p8" rev-parse claude/311-segunda-parte)"; tap_check $? "adr-008: <N>-test/ está en la punta del worktree de la épica"
tap_run nota 0 python3 -c "$NOTA_PY" "$W8/309-test"
es "$nota" = "$W8/309"; tap_check $? "adr-008: <N>-test/ anota en su directorio git el worktree que lo generó"
tap_run punta 0 git -C "$TMP/p8" commit-tree -p claude/311-segunda-parte -m avance "claude/311-segunda-parte^{tree}"
git -C "$TMP/p8" update-ref refs/heads/claude/311-segunda-parte "$punta"
tap_run out 0 "$PREPARAR" --test
es "$TAP_RC" -eq 0; tap_check $? "adr-008: --test con <N>-test/ existente termina bien"
es "$(wt_campo "$W8/309-test" HEAD)" = "$punta"; tap_check $? "adr-008: --test otra vez lleva <N>-test/ a la punta nueva de la épica"
mkdir -p "$W8/develop"
cd "$W8/develop" || exit 2
tap_run out 64 "$PREPARAR" --test
es "$TAP_RC" -eq 64; tap_check $? "adr-008: --test desde develop/ es uso inválido (64)"

# --done: devuelve develop/ a HEAD suelto sobre origin/<base>, solo con el árbol limpio y la rama pusheada.
cd "$TMP/p8" || exit 2
export BASE=develop
tap_run out 0 "$PREPARAR" 301 --worktree
tap_run punta 0 git -C "$TMP/p8" commit-tree -p claude/301-con-develop -m trabajo "claude/301-con-develop^{tree}"
git -C "$TMP/p8" update-ref refs/heads/claude/301-con-develop "$punta"
cd "$W8/develop" || exit 2
tap_run out 75 "$PREPARAR" --done
es "$TAP_RC" -eq 75; tap_check $? "adr-008: --done con commits sin pushear falla con 75"
grep -qi "push" <<<"$out"; tap_check $? "adr-008: --done con commits sin pushear pide pushear"
es "$(wt_campo "$W8/develop" branch)" = claude/301-con-develop; tap_check $? "adr-008: --done con commits sin pushear no mueve develop/"
git -C "$TMP/p8" push -q origin claude/301-con-develop 2>/dev/null
tap_run out 0 "$PREPARAR" --done
es "$TAP_RC" -eq 0; tap_check $? "adr-008: --done con la rama pusheada termina bien"
es "$(wt_campo "$W8/develop" branch)" = "(detached)"; tap_check $? "adr-008: --done deja develop/ con HEAD suelto"
es "$(wt_campo "$W8/develop" HEAD)" = "$(git -C "$TMP/p8" rev-parse origin/develop)"; tap_check $? "adr-008: --done deja develop/ sobre origin/<base>"
# Hallazgos de /code-review: un hotfix se retoma sin --hotfix; --done mira los commits, no si la rama existe en origin.
tap_run out 0 "$PREPARAR" 302 --worktree
grep -q "^Existing branch: claude/hotfix/302-arreglo-urgente (resuming)" <<<"$out"; tap_check $? "adr-008: sin --hotfix, retoma la rama claude/hotfix/<n>-… del issue"
grep -qx "PR base: main" <<<"$out"; tap_check $? "adr-008: un hotfix retomado sin --hotfix sigue con el PR a main"
tap_run out 0 "$PREPARAR" --done
es "$TAP_RC" -eq 0; tap_check $? "adr-008: --done con una rama sin commits propios que nunca se pusheó termina bien"
git -C "$W8/develop" switch -q --detach origin/develop 2>/dev/null
git -C "$W8/develop" commit -q --allow-empty -m suelto
tap_run out 75 "$PREPARAR" --done
es "$TAP_RC" -eq 75; tap_check $? "adr-008: --done con commits sobre HEAD suelto que no están en origin falla con 75"
git -C "$W8/develop" switch -q --detach origin/develop 2>/dev/null
cd "$W8/309" || exit 2
tap_run out 64 "$PREPARAR" --done
es "$TAP_RC" -eq 64; tap_check $? "adr-008: --done fuera de develop/ es uso inválido (64)"
cd "$TMP/p8" || exit 2
export BASE=main
unset WORKTREE_LOCK_PID WORKTREE_LOCK_AGENT

# Los lectores reconocen el issue de claude/<type>/<n>-… y de claude/<n>-…, con la misma regla (la de flow.py).
# El perfil chico borra project-status, checks/ y labeler.yml, y su labels.yml no lee la rama (profiles/small/DELETE):
# se chequean los que están.
RAIZ="$AQUI/../../.."
DISP="$RAIZ/.claude/skills/project-status/available.sh"
F=$(sed -n 's/^RAMA_RE = re.compile(r"\(.*\)").*/\1/p' "$RAIZ/scripts/agents/flow.py")
LEE='import re,sys; m=re.match(sys.argv[1], sys.argv[2]); print(m.group(1) if m else "-")'
tap_run out 0 python3 -c "$LEE" "$F" "claude/audit/64-x"; es "$out" = 64; tap_check $? "flow.py lee el issue de claude/<type>/<n>-…"
tap_run out 0 python3 -c "$LEE" "$F" "release/2026-11-10"; es "$out" = -; tap_check $? "flow.py no lee un issue de release/2026-11-10"
J=$(sed -n 's|.*const rama = pr.head.ref.match(/\(.*\)/);.*|\1|p' "$RAIZ/.github/workflows/labels.yml" | sed 's|\\/|/|g')
if [ -n "$J" ]; then
  es "$J" = "$F"; tap_check $? "labels.yml lee el issue de la rama con la regla de flow.py"
fi
if [ -e "$RAIZ/scripts/agents/checks/pr-metadata" ]; then
  P=$(sed -n 's/^BRANCH_ISSUE = re.compile(r"\(.*\)").*/\1/p' "$RAIZ/scripts/agents/checks/pr-metadata")
  es "$P" = "$F"; tap_check $? "pr-metadata lee el issue de la rama con la regla de flow.py"
fi
if [ -e "$DISP" ]; then
  A=$(sed -n 's/.*capture("\(.*\)")?.*/\1/p' "$DISP" | sed 's/(?<n>/(/; s/\[0-9\]/\\d/')
  es "$A" = "$F"; tap_check $? "available.sh lee el issue de la rama con la regla de flow.py"
  MAPEO=$(awk "/^MAPEO='/{f=1; sub(/^MAPEO='/, \"\"); print; next} f && /^ *\| group_by/{sub(/'\$/, \"\"); print; exit} f" "$DISP")
  m=$(jq -c "$MAPEO" <<<'[{"number":1,"headRefName":"claude/fix/60-x","body":"","closingIssuesReferences":[]},{"number":2,"headRefName":"claude/61-x","body":"","closingIssuesReferences":[]},{"number":3,"headRefName":"feat/62-x","body":"","closingIssuesReferences":[]},{"number":4,"headRefName":"claude/fix/x-63","body":"","closingIssuesReferences":[]},{"number":5,"headRefName":"release/2026-11-10","body":"","closingIssuesReferences":[]}]')
  es "$m" = '{"60":[1],"61":[2],"62":[3]}'; tap_check $? "available.sh lee el issue de claude/<type>/<n>-…, claude/<n>-… y <type>/<n>-…, y no de release/2026-11-10"
fi
if [ -e "$RAIZ/.github/labeler.yml" ]; then
  # Cada label con su rama claude/<type>/: borrar una línea o una entrada cambia la lista.
  # shellcheck disable=SC2016  # el $ es de awk
  tap_run out 0 awk '/^"type:/{l=$1} match($0, /\^claude\/[a-z]+\//){print l, substr($0, RSTART, RLENGTH)}' "$RAIZ/.github/labeler.yml"
  es "$out" = "$(printf '%s\n' '"type:feature": ^claude/feat/' '"type:bug": ^claude/fix/' '"type:task": ^claude/chore/' '"type:docs": ^claude/docs/' '"type:audit": ^claude/audit/')"
  tap_check $? "labeler.yml pone el tipo de claude/<type>/… para los 5 tipos"
fi

tap_done
