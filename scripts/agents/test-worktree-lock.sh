#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2319,SC2016  # los programas awk van entre comillas simples; out lo asigna tap_run; el $? de una aserción es el de la aserción
# Tests de scripts/agents/worktree-lock.sh (#267): un worktree tiene un solo dueño vivo.
# El candado vive en el directorio git del worktree (no en el árbol de trabajo), así que nunca se commitea.
# Uso: bash scripts/agents/test-worktree-lock.sh
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
LOCK="$RAIZ/scripts/agents/worktree-lock.sh"
TMP=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/test-worktree-lock-XXXXXX")" && pwd -P)
# shellcheck source=/dev/null
. "$RAIZ/scripts/agents/tap.sh"
tap_begin "$0"
tap_at_exit "kill \$VIVO 2>/dev/null; rm -rf \"\$TMP\""
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

git init -q -b main "$TMP/proj" && git -C "$TMP/proj" commit -q --allow-empty -m base
git -C "$TMP/proj" worktree add -q -b rama "$TMP/wt" 2>/dev/null
GDIR=$(git -C "$TMP/wt" rev-parse --absolute-git-dir)

# Un proceso vivo que hace de "otro agente" y un pid que ya no existe.
sleep 300 &
VIVO=$!
sleep 0 &
MUERTO=$!
wait "$MUERTO"
export WORKTREE_LOCK_AGENT=agente-a
out=""
# Contenido del candado en $LK ("" si no existe): sin leer un archivo que falta, que sería un crash y no un caso fallido.
leer() { LK=""; if [ -f "$GDIR/agent-lock" ]; then LK=$(cat "$GDIR/agent-lock"); fi; }

# 1. Sin candado: lo toma y lo escribe en el directorio git, no en el árbol de trabajo.
export WORKTREE_LOCK_PID=$VIVO
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; tap_check $? "sin candado: claim dice claimed"
[ -f "$GDIR/agent-lock" ]; tap_check $? "sin candado: el candado queda en el directorio git del worktree"
n=$(git -C "$TMP/wt" status --porcelain | wc -l | tr -d ' ')
[ "$n" = 0 ]; tap_check $? "sin candado: el candado no aparece en git status (no se commitea)"
leer; grep -qx "pid=$VIVO" <<<"$LK"; tap_check $? "sin candado: el candado guarda el pid del dueño"
leer; grep -qx 'agent=agente-a' <<<"$LK"; tap_check $? "sin candado: el candado guarda el nombre del agente"

# 2. El mismo dueño vuelve a tomarlo (retoma su propio worktree).
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; tap_check $? "mismo dueño: claim dice claimed"

# 3. Otro agente vivo lo tiene: avisa quién y no lo pisa.
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "dueño vivo: claim dice held y quién lo tiene"
grep -q "pid $VIVO" <<<"$out"; tap_check $? "dueño vivo: el mensaje incluye el pid del dueño"
leer; grep -qx "pid=$VIVO" <<<"$LK"; tap_check $? "dueño vivo: el candado no se pisa"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "dueño vivo: status dice held"

# 4. Dueño muerto: el candado se ignora y se reemplaza.
cat >"$GDIR/agent-lock" <<LK
pid=$MUERTO
start=Thu Jan  1 00:00:00 1970
agent=agente-viejo
since=2026-01-01T00:00:00Z
LK
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -qx "stale" <<<"$out"; tap_check $? "dueño muerto: status dice stale"
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; tap_check $? "dueño muerto: claim lo reemplaza"
leer; grep -qx 'agent=agente-b' <<<"$LK"; tap_check $? "dueño muerto: el candado nuevo es del agente nuevo"

# 5. El pid está vivo pero es otro proceso (el sistema lo reutilizó): hora de inicio distinta, candado viejo.
cat >"$GDIR/agent-lock" <<LK
pid=$VIVO
start=Thu Jan  1 00:00:00 1970
agent=agente-viejo
since=2026-01-01T00:00:00Z
LK
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -qx "stale" <<<"$out"; tap_check $? "pid reutilizado: status dice stale"

# 6. Sin candado, status dice free.
rm -f "$GDIR/agent-lock"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -qx "free" <<<"$out"; tap_check $? "sin candado: status dice free"

# 6b. La identidad es pid + nombre de agente: los subagentes de un mismo proceso claude comparten el pid.
rm -f "$GDIR/agent-lock"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" claim "$TMP/wt"
export WORKTREE_LOCK_AGENT=agente-b
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "mismo pid y otro nombre de agente: claim dice held"
leer; grep -qx 'agent=agente-a' <<<"$LK"; tap_check $? "mismo pid y otro nombre de agente: el candado no se pisa"
export WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; tap_check $? "mismo pid y mismo nombre: claim dice claimed"

# 6c. release: solo el dueño suelta el candado.
export WORKTREE_LOCK_AGENT=agente-b
tap_run out 0 "$LOCK" release "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "release de otro agente: dice held"
leer; grep -qx 'agent=agente-a' <<<"$LK"; tap_check $? "release de otro agente: no suelta el candado"
export WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" release "$TMP/wt"
grep -qx "released" <<<"$out"; tap_check $? "release del dueño: dice released"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -qx "free" <<<"$out"; tap_check $? "release del dueño: el worktree queda free"
tap_run out 0 "$LOCK" release "$TMP/wt"
grep -qx "free" <<<"$out"; tap_check $? "release sin candado: dice free"

# 6d. Sin WORKTREE_LOCK_PID, el dueño es el ancestro claude más cercano (un bash que se llama claude).
unset WORKTREE_LOCK_PID
rm -f "$GDIR/agent-lock"
mkdir -p "$TMP/bin"
ln -s "$(command -v bash)" "$TMP/bin/claude"
cat >"$TMP/ancestro.sh" <<AN
echo \$\$ >"$TMP/ancestro.pid"
"$LOCK" claim "$TMP/wt" >/dev/null
AN
tap_run out 0 "$TMP/bin/claude" "$TMP/ancestro.sh"
leer; grep -qx "pid=$(cat "$TMP/ancestro.pid")" <<<"$LK"; tap_check $? "sin WORKTREE_LOCK_PID: el dueño es el ancestro claude"

# 6e. Toma de un candado stale (#267, review del PR #268): dos agentes que lo ven stale no pueden quedar los dos con claimed.
# Un date falso (el claim lo llama después de ver el estado y antes de reemplazar) deja que el agente B tome el candado
# justo en ese hueco; A, que ya lo vio stale, no tiene que borrarle el candado recién tomado a B.
unset WORKTREE_LOCK_PID
cat >"$GDIR/agent-lock" <<LK
pid=$MUERTO
start=Thu Jan  1 00:00:00 1970
agent=agente-viejo
since=2026-01-01T00:00:00Z
LK
mkdir -p "$TMP/fake"
ORIG_PATH=$PATH
cat >"$TMP/fake/date" <<FD
#!/usr/bin/env bash
if [ ! -f "$TMP/fake/ya" ]; then
  : >"$TMP/fake/ya"
  PATH="$ORIG_PATH" WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b "$LOCK" claim "$TMP/wt" >"$TMP/fake/b.out"
fi
PATH="$ORIG_PATH" exec date "\$@"
FD
chmod +x "$TMP/fake/date"
PATH="$TMP/fake:$ORIG_PATH" WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a "$LOCK" claim "$TMP/wt" >"$TMP/fake/a.out"
grep -qx claimed "$TMP/fake/b.out"; tap_check $? "candado stale: el agente que llega en el hueco toma el candado (claimed)"
grep -q '^held: agente-b' "$TMP/fake/a.out"; tap_check $? "candado stale: el agente que lo vio stale no pisa al que ya lo tomó (held)"
leer; grep -qx 'agent=agente-b' <<<"$LK"; tap_check $? "candado stale: el candado queda del agente que lo tomó primero"

# 6f. Un claim que muere antes de ln/mv no deja agent-lock.XXXXXX en el directorio git.
rm -f "$GDIR/agent-lock"
# Este date falso le manda TERM al claim (el proceso que lo llamó, o su padre si es el subshell de $(…)) y sigue.
cat >"$TMP/fake/date" <<FD
#!/usr/bin/env bash
for p in \$PPID \$(ps -o ppid= -p \$PPID); do
  case \$(ps -o args= -p \$p) in *" claim "*) kill -TERM \$p ;; esac
done
sleep 1
PATH="$ORIG_PATH" exec date "\$@"
FD
tap_run out 143 env PATH="$TMP/fake:$ORIG_PATH" WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a "$LOCK" claim "$TMP/wt"
sobras=$(find "$GDIR" -maxdepth 1 -name 'agent-lock.*' | wc -l | tr -d ' ')
[ "$sobras" = 0 ]; tap_check $? "claim interrumpido: no deja agent-lock.XXXXXX en el directorio git"
rm -f "$GDIR"/agent-lock.* "$GDIR/agent-lock"

# 6g. /orchestrate: prepare.sh toma el candado como (pid del orquestador, su nombre) y los subagentes comparten ese pid:
# el orquestador lo suelta antes de lanzar, y entonces el subagente (otro nombre, mismo pid) puede tomarlo.
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=orquestador
tap_run out 0 "$LOCK" claim "$TMP/wt"
tap_run out 0 "$LOCK" release "$TMP/wt"
export WORKTREE_LOCK_AGENT=implementer-267
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "orquestador: soltado el candado, el subagente (mismo pid) lo toma"
rm -f "$GDIR/agent-lock"

# 7. Las docs dicen que el reviewer hace implementar en un worktree propio y qué hace el candado. Se busca por contenido
# (un proyecto instalado en español tiene el texto en español en el archivo sin .es y no tiene los .es.md).
# Si falta el archivo, el caso falla (el último comando es la aserción [ -f ]): no es un crash ni un return 1.
mencion() { # mencion <archivo> <texto en inglés> <texto en español>
  local f="$RAIZ/$1"
  if [ ! -f "$f" ]; then
    [ -f "$f" ]
  elif grep -qF -- "$2" "$f"; then
    :
  else
    grep -qF -- "$3" "$f"
  fi
}
# Un proyecto chico (mode: small) no tiene agentes: el init no instala el contrato, el reviewer ni review-pr.
CHICO=0
if [ -f "$RAIZ/.agent-kit.json" ] && grep -q '"mode": *"small"' "$RAIZ/.agent-kit.json"; then CHICO=1; fi
SIN="proyecto chico (mode: small): no tiene el contrato de subagentes, el reviewer ni review-pr"
if [ "$CHICO" = 1 ]; then tap_skip "contrato: nombra el candado agent-lock" "$SIN"; else mencion docs/agents/subagent-contract.md agent-lock agent-lock; tap_check $? "contrato: nombra el candado agent-lock"; fi
if [ "$CHICO" = 1 ]; then tap_skip "contrato: el implementer de un reviewer usa su worktree propio" "$SIN"; else mencion docs/agents/subagent-contract.md "own worktree" "worktree propio"; tap_check $? "contrato: el implementer de un reviewer usa su worktree propio"; fi
if [ "$CHICO" = 1 ]; then tap_skip "reviewer: hace implementar en un worktree propio" "$SIN"; else mencion .claude/agents/reviewer.md "own worktree" "worktree propio"; tap_check $? "reviewer: hace implementar en un worktree propio"; fi
if [ "$CHICO" = 1 ]; then tap_skip "review-pr: el implementer del reviewer usa un worktree propio" "$SIN"; else mencion .claude/skills/review-pr/SKILL.md "own worktree" "worktree propio"; tap_check $? "review-pr: el implementer del reviewer usa un worktree propio"; fi
if [ "$CHICO" = 1 ]; then tap_skip "contrato: pide fijar WORKTREE_LOCK_AGENT a cada subagente" "$SIN"; else mencion docs/agents/subagent-contract.md WORKTREE_LOCK_AGENT WORKTREE_LOCK_AGENT; tap_check $? "contrato: pide fijar WORKTREE_LOCK_AGENT a cada subagente"; fi

if [ "$CHICO" = 1 ]; then tap_skip "orchestrate: suelta el candado antes de lanzar al subagente" "$SIN"; else mencion .claude/skills/orchestrate/SKILL.md "worktree-lock.sh release" "worktree-lock.sh release"; tap_check $? "orchestrate: suelta el candado antes de lanzar al subagente"; fi
if [ "$CHICO" = 1 ]; then tap_skip "orchestrate: pasa WORKTREE_LOCK_AGENT a prepare.sh" "$SIN"; else mencion .claude/skills/orchestrate/SKILL.md WORKTREE_LOCK_AGENT WORKTREE_LOCK_AGENT; tap_check $? "orchestrate: pasa WORKTREE_LOCK_AGENT a prepare.sh"; fi
if [ "$CHICO" = 1 ]; then tap_skip "contrato: el orquestador suelta el candado de prepare.sh" "$SIN"; else mencion docs/agents/subagent-contract.md "orchestrator releases" "orquestador suelta"; tap_check $? "contrato: el orquestador suelta el candado de prepare.sh"; fi

# Los hermanos en español existen solo en un proyecto instalado en inglés.
if [ -f "$RAIZ/docs/agents/subagent-contract.es.md" ]; then grep -qF -- "agent-lock" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): nombra el candado agent-lock"; else tap_skip "contrato (es): nombra el candado agent-lock" "no existe docs/agents/subagent-contract.es.md en este proyecto"; fi
if [ -f "$RAIZ/docs/agents/subagent-contract.es.md" ]; then grep -qF -- "worktree propio" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): el implementer de un reviewer usa su worktree propio"; else tap_skip "contrato (es): el implementer de un reviewer usa su worktree propio" "no existe docs/agents/subagent-contract.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/i18n/agents/reviewer.es.md" ]; then grep -qF -- "worktree propio" "$RAIZ/.claude/i18n/agents/reviewer.es.md"; tap_check $? "reviewer (es): hace implementar en un worktree propio"; else tap_skip "reviewer (es): hace implementar en un worktree propio" "no existe .claude/i18n/agents/reviewer.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/skills/review-pr/SKILL.es.md" ]; then grep -qF -- "worktree propio" "$RAIZ/.claude/skills/review-pr/SKILL.es.md"; tap_check $? "review-pr (es): el implementer del reviewer usa un worktree propio"; else tap_skip "review-pr (es): el implementer del reviewer usa un worktree propio" "no existe .claude/skills/review-pr/SKILL.es.md en este proyecto"; fi
if [ -f "$RAIZ/docs/agents/subagent-contract.es.md" ]; then grep -qF -- "WORKTREE_LOCK_AGENT" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): pide fijar WORKTREE_LOCK_AGENT a cada subagente"; else tap_skip "contrato (es): pide fijar WORKTREE_LOCK_AGENT a cada subagente" "no existe docs/agents/subagent-contract.es.md en este proyecto"; fi

if [ -f "$RAIZ/.claude/skills/orchestrate/SKILL.es.md" ]; then grep -qF -- "worktree-lock.sh release" "$RAIZ/.claude/skills/orchestrate/SKILL.es.md"; tap_check $? "orchestrate (es): suelta el candado antes de lanzar al subagente"; else tap_skip "orchestrate (es): suelta el candado antes de lanzar al subagente" "no existe SKILL.es.md de orchestrate en este proyecto"; fi
if [ -f "$RAIZ/docs/agents/subagent-contract.es.md" ]; then grep -qF -- "orquestador suelta" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): el orquestador suelta el candado de prepare.sh"; else tap_skip "contrato (es): el orquestador suelta el candado de prepare.sh" "no existe docs/agents/subagent-contract.es.md en este proyecto"; fi

# 8. El candado tiene que cubrir el trabajo del subagente (#267, 2.ª review del PR #268): el orquestador lo suelta antes
# de lanzar, así que el subagente lo toma con su propio nombre al empezar (worktree-lock.sh claim). Sin eso, el worktree
# queda libre justo mientras se trabaja.
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=implementer-267
tap_run out 0 "$LOCK" claim "$TMP/wt"
# El subagente comparte el pid con el orquestador: al terminar suelta con su nombre, y el siguiente agente de la sesión
# (la ronda de arreglos del reviewer, un relanzamiento) puede tomarlo. Sin soltar, el pid sigue vivo y daría held.
tap_run out 0 "$LOCK" release "$TMP/wt"
export WORKTREE_LOCK_AGENT=orquestador
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "subagente que suelta el candado: el siguiente agente de la sesión lo toma"
rm -f "$GDIR/agent-lock"
if [ "$CHICO" = 1 ]; then
  tap_skip "implementer: toma el candado al empezar" "$SIN"
  tap_skip "implementer-light: toma el candado al empezar" "$SIN"
  tap_skip "orchestrate: dice que el subagente toma el candado" "$SIN"
  tap_skip "contrato: el subagente toma el candado con su nombre" "$SIN"
  tap_skip "implementer: suelta el candado al terminar" "$SIN"
  tap_skip "implementer-light: suelta el candado al terminar" "$SIN"
  tap_skip "orchestrate: suelta en nombre del subagente si no lo soltó" "$SIN"
  tap_skip "contrato: el release lleva WORKTREE_LOCK_AGENT con el nombre" "$SIN"
  tap_skip "prepare.sh: la ayuda del release lleva WORKTREE_LOCK_AGENT con el nombre" "$SIN"
  tap_skip "implementer: ante held devuelve solo question" "$SIN"
else
  mencion .claude/agents/implementer.md "worktree-lock.sh claim" "worktree-lock.sh claim"; tap_check $? "implementer: toma el candado al empezar"
  mencion .claude/agents/implementer-light.md "worktree-lock.sh claim" "worktree-lock.sh claim"; tap_check $? "implementer-light: toma el candado al empezar"
  mencion .claude/skills/orchestrate/SKILL.md "worktree-lock.sh claim" "worktree-lock.sh claim"; tap_check $? "orchestrate: dice que el subagente toma el candado"
  mencion docs/agents/subagent-contract.md "worktree-lock.sh claim" "worktree-lock.sh claim"; tap_check $? "contrato: el subagente toma el candado con su nombre"
  mencion .claude/agents/implementer.md "worktree-lock.sh release" "worktree-lock.sh release"; tap_check $? "implementer: suelta el candado al terminar"
  mencion .claude/agents/implementer-light.md "worktree-lock.sh release" "worktree-lock.sh release"; tap_check $? "implementer-light: suelta el candado al terminar"
  mencion .claude/skills/orchestrate/SKILL.md "on its behalf" "en su nombre"; tap_check $? "orchestrate: suelta en nombre del subagente si no lo soltó"
  mencion docs/agents/subagent-contract.md "WORKTREE_LOCK_AGENT=<name> scripts/agents/worktree-lock.sh release" "WORKTREE_LOCK_AGENT=<nombre> scripts/agents/worktree-lock.sh release"; tap_check $? "contrato: el release lleva WORKTREE_LOCK_AGENT con el nombre"
  mencion .claude/skills/implement-issue/prepare.sh "WORKTREE_LOCK_AGENT=<name> worktree-lock.sh release" "WORKTREE_LOCK_AGENT=<nombre> worktree-lock.sh release"; tap_check $? "prepare.sh: la ayuda del release lleva WORKTREE_LOCK_AGENT con el nombre"
  mencion .claude/agents/implementer.md "return \`question\` (" "devolvé \`question\` ("; tap_check $? "implementer: ante held devuelve solo question"
fi
if [ -f "$RAIZ/.claude/i18n/agents/implementer.es.md" ]; then grep -qF -- "worktree-lock.sh claim" "$RAIZ/.claude/i18n/agents/implementer.es.md"; tap_check $? "implementer (es): toma el candado al empezar"; else tap_skip "implementer (es): toma el candado al empezar" "no existe .claude/i18n/agents/implementer.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/i18n/agents/implementer-light.es.md" ]; then grep -qF -- "worktree-lock.sh claim" "$RAIZ/.claude/i18n/agents/implementer-light.es.md"; tap_check $? "implementer-light (es): toma el candado al empezar"; else tap_skip "implementer-light (es): toma el candado al empezar" "no existe .claude/i18n/agents/implementer-light.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/skills/orchestrate/SKILL.es.md" ]; then grep -qF -- "worktree-lock.sh claim" "$RAIZ/.claude/skills/orchestrate/SKILL.es.md"; tap_check $? "orchestrate (es): dice que el subagente toma el candado"; else tap_skip "orchestrate (es): dice que el subagente toma el candado" "no existe .claude/skills/orchestrate/SKILL.es.md en este proyecto"; fi
if [ -f "$RAIZ/docs/agents/subagent-contract.es.md" ]; then grep -qF -- "worktree-lock.sh claim" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): el subagente toma el candado con su nombre"; else tap_skip "contrato (es): el subagente toma el candado con su nombre" "no existe docs/agents/subagent-contract.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/i18n/agents/implementer.es.md" ]; then grep -qF -- "worktree-lock.sh release" "$RAIZ/.claude/i18n/agents/implementer.es.md"; tap_check $? "implementer (es): suelta el candado al terminar"; else tap_skip "implementer (es): suelta el candado al terminar" "no existe .claude/i18n/agents/implementer.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/i18n/agents/implementer-light.es.md" ]; then grep -qF -- "worktree-lock.sh release" "$RAIZ/.claude/i18n/agents/implementer-light.es.md"; tap_check $? "implementer-light (es): suelta el candado al terminar"; else tap_skip "implementer-light (es): suelta el candado al terminar" "no existe .claude/i18n/agents/implementer-light.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/skills/orchestrate/SKILL.es.md" ]; then grep -qF -- "en su nombre" "$RAIZ/.claude/skills/orchestrate/SKILL.es.md"; tap_check $? "orchestrate (es): suelta en nombre del subagente si no lo soltó"; else tap_skip "orchestrate (es): suelta en nombre del subagente si no lo soltó" "no existe .claude/skills/orchestrate/SKILL.es.md en este proyecto"; fi
if [ -f "$RAIZ/docs/agents/subagent-contract.es.md" ]; then grep -qF -- "WORKTREE_LOCK_AGENT=<nombre> scripts/agents/worktree-lock.sh release" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): el release lleva WORKTREE_LOCK_AGENT con el nombre"; else tap_skip "contrato (es): el release lleva WORKTREE_LOCK_AGENT con el nombre" "no existe docs/agents/subagent-contract.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/i18n/agents/implementer.es.md" ]; then grep -qF -- "devolvé \`question\` (" "$RAIZ/.claude/i18n/agents/implementer.es.md"; tap_check $? "implementer (es): ante held devuelve solo question"; else tap_skip "implementer (es): ante held devuelve solo question" "no existe .claude/i18n/agents/implementer.es.md en este proyecto"; fi

# 9. Una sesión de review que hace implementar los arreglos (review-pr, #262) hace lo mismo que el orquestador: toma el
# candado con su nombre, lo suelta antes de lanzar, y el implementer (mismo pid, otro nombre) lo toma y lo suelta al terminar.
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=sesion-review
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "sesión de review: toma el candado con su nombre (claimed)"
tap_run out 0 "$LOCK" release "$TMP/wt"
grep -qx released <<<"$out"; tap_check $? "sesión de review: lo suelta antes de lanzar al implementer (released)"
export WORKTREE_LOCK_AGENT=implementer-268
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "sesión de review: el implementer (mismo pid, otro nombre) toma el candado (claimed)"
tap_run out 0 "$LOCK" release "$TMP/wt"
grep -qx released <<<"$out"; tap_check $? "sesión de review: el implementer lo suelta al terminar (released)"
export WORKTREE_LOCK_AGENT=sesion-review
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "sesión de review: tras soltar el implementer, la sesión toma el candado de nuevo"
rm -f "$GDIR/agent-lock"

# Docs de la sesión de review.
if [ "$CHICO" = 1 ]; then
  tap_skip "review-pr: la sesión fija WORKTREE_LOCK_AGENT al correr prepare.sh" "$SIN"
  tap_skip "review-pr: la sesión suelta el candado antes de lanzar al implementer" "$SIN"
  tap_skip "review-pr: la sesión suelta antes de lanzar al implementer, no después" "$SIN"
  tap_skip "contrato: la sesión de revisión suelta el candado como el orquestador" "$SIN"
  tap_skip "reviewer: el implementer del arreglo lleva su WORKTREE_LOCK_AGENT" "$SIN"
else
  mencion .claude/skills/review-pr/SKILL.md "WORKTREE_LOCK_AGENT=<your name> .claude/skills/implement-issue/prepare.sh" "WORKTREE_LOCK_AGENT=<tu nombre> .claude/skills/implement-issue/prepare.sh"; tap_check $? "review-pr: la sesión fija WORKTREE_LOCK_AGENT al correr prepare.sh"
  mencion .claude/skills/review-pr/SKILL.md "before launching the \`implementer\`" "antes de lanzar al \`implementer\`"; tap_check $? "review-pr: la sesión suelta antes de lanzar al implementer, no después"
  mencion .claude/skills/review-pr/SKILL.md "worktree-lock.sh release" "worktree-lock.sh release"; tap_check $? "review-pr: la sesión suelta el candado antes de lanzar al implementer"
  mencion docs/agents/subagent-contract.md "review session releases" "sesión de revisión suelta"; tap_check $? "contrato: la sesión de revisión suelta el candado como el orquestador"
  mencion .claude/agents/reviewer.md "WORKTREE_LOCK_AGENT" "WORKTREE_LOCK_AGENT"; tap_check $? "reviewer: el implementer del arreglo lleva su WORKTREE_LOCK_AGENT"
fi
if [ -f "$RAIZ/.claude/skills/review-pr/SKILL.es.md" ]; then grep -qF -- "WORKTREE_LOCK_AGENT=<tu nombre> .claude/skills/implement-issue/prepare.sh" "$RAIZ/.claude/skills/review-pr/SKILL.es.md"; tap_check $? "review-pr (es): la sesión fija WORKTREE_LOCK_AGENT al correr prepare.sh"; else tap_skip "review-pr (es): la sesión fija WORKTREE_LOCK_AGENT al correr prepare.sh" "no existe .claude/skills/review-pr/SKILL.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/skills/review-pr/SKILL.es.md" ]; then grep -qF -- "antes de lanzar al \`implementer\`" "$RAIZ/.claude/skills/review-pr/SKILL.es.md"; tap_check $? "review-pr (es): la sesión suelta antes de lanzar al implementer, no después"; else tap_skip "review-pr (es): la sesión suelta antes de lanzar al implementer, no después" "no existe .claude/skills/review-pr/SKILL.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/skills/review-pr/SKILL.es.md" ]; then grep -qF -- "worktree-lock.sh release" "$RAIZ/.claude/skills/review-pr/SKILL.es.md"; tap_check $? "review-pr (es): la sesión suelta el candado antes de lanzar al implementer"; else tap_skip "review-pr (es): la sesión suelta el candado antes de lanzar al implementer" "no existe .claude/skills/review-pr/SKILL.es.md en este proyecto"; fi
if [ -f "$RAIZ/docs/agents/subagent-contract.es.md" ]; then grep -qF -- "sesión de revisión suelta" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): la sesión de revisión suelta el candado como el orquestador"; else tap_skip "contrato (es): la sesión de revisión suelta el candado como el orquestador" "no existe docs/agents/subagent-contract.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/i18n/agents/reviewer.es.md" ]; then grep -qF -- "WORKTREE_LOCK_AGENT" "$RAIZ/.claude/i18n/agents/reviewer.es.md"; tap_check $? "reviewer (es): el implementer del arreglo lleva su WORKTREE_LOCK_AGENT"; else tap_skip "reviewer (es): el implementer del arreglo lleva su WORKTREE_LOCK_AGENT" "no existe .claude/i18n/agents/reviewer.es.md en este proyecto"; fi

# 10. La hora de inicio del dueño no depende de la zona horaria de quien mira: dos agentes con TZ distinto ven el mismo
# candado vivo (ps -o lstart sale en la hora local), no uno stale que se reemplaza.
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-tz
export TZ=UTC
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "zona horaria: el candado se toma con TZ=UTC (claimed)"
export TZ=Asia/Tokyo
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -q '^held: agente-tz' <<<"$out"; tap_check $? "zona horaria: con otro TZ el candado vivo sigue held, no stale"
unset TZ
rm -f "$GDIR/agent-lock"

# 11. El mutex de claim: con uno vivo, claim no pasa de largo (espera y sale con 64); con uno cuyo dueño murió, lo retira.
printf 'pid=%s\n' "$VIVO" >"$GDIR/agent-lock.mutex"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-mutex
tap_run out 64 "$LOCK" claim "$TMP/wt"
[ ! -f "$GDIR/agent-lock" ]; tap_check $? "mutex vivo: claim no toma el candado mientras otro claim está adentro"
rm -f "$GDIR/agent-lock.mutex"
printf 'pid=%s\n' "$MUERTO" >"$GDIR/agent-lock.mutex"
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "mutex muerto: claim retira el mutex de un dueño muerto y toma el candado (claimed)"
rm -f "$GDIR/agent-lock" "$GDIR/agent-lock.mutex"

# 12. Un agente de bk (#276): `bk run` corre prepare.sh con el nombre <n>-<rol> y suelta el candado antes de lanzar; el agente
# lo toma al empezar con el nombre de su BK_TASK_DIR y `bk done` lo suelta. Una sesión de review no entra mientras vive.
CALLER=$$
unset WORKTREE_LOCK_PID WORKTREE_LOCK_AGENT
export WORKTREE_LOCK_PID=$CALLER WORKTREE_LOCK_AGENT=276-implementer
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "bk run: prepare.sh toma el candado con el nombre <n>-<rol>"
tap_run out 0 "$LOCK" release "$TMP/wt"
grep -qx released <<<"$out"; tap_check $? "bk run: suelta el candado con el mismo nombre antes de lanzar (released)"
mkdir -p "$TMP/tasks/276-implementer"
unset WORKTREE_LOCK_AGENT
export WORKTREE_LOCK_PID=$VIVO BK_TASK_DIR="$TMP/tasks/276-implementer"
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "agente de bk: toma el candado sin WORKTREE_LOCK_AGENT (claimed)"
leer; grep -qx 'agent=276-implementer' <<<"$LK"; tap_check $? "agente de bk: el nombre del candado sale de BK_TASK_DIR"
unset BK_TASK_DIR
export WORKTREE_LOCK_PID=$CALLER WORKTREE_LOCK_AGENT=sesion-review
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: 276-implementer' <<<"$out"; tap_check $? "agente de bk vivo: la sesión de review con prepare.sh con nombre recibe held"
export WORKTREE_LOCK_PID=$VIVO BK_TASK_DIR="$TMP/tasks/276-implementer"
unset WORKTREE_LOCK_AGENT
tap_run out 0 "$LOCK" release "$TMP/wt"
grep -qx released <<<"$out"; tap_check $? "bk done: el agente suelta el candado (released)"
unset BK_TASK_DIR
export WORKTREE_LOCK_PID=$CALLER WORKTREE_LOCK_AGENT=sesion-review
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx claimed <<<"$out"; tap_check $? "tras bk done: la sesión de review toma el candado (claimed)"
rm -f "$GDIR/agent-lock"
unset WORKTREE_LOCK_PID WORKTREE_LOCK_AGENT

# Docs del agente de bk (#276).
if [ "$CHICO" = 1 ]; then
  tap_skip "contrato: bk run suelta el candado antes de lanzar al agente de bk" "$SIN"
  tap_skip "contrato: el agente de bk toma el candado como primer paso" "$SIN"
  tap_skip "contrato: bk done suelta el candado" "$SIN"
  tap_skip "orchestrate: bk run suelta el candado" "$SIN"
  tap_skip "review-pr: un worktree creado por bk run lo tiene el agente de bk" "$SIN"
else
  mencion docs/agents/subagent-contract.md "\`bk run\` releases the worktree lock" "\`bk run\` suelta el candado del worktree"; tap_check $? "contrato: bk run suelta el candado antes de lanzar al agente de bk"
  mencion docs/agents/subagent-contract.md "first step is to take it with \`scripts/agents/worktree-lock.sh claim" "primer paso es tomarlo con \`scripts/agents/worktree-lock.sh claim"; tap_check $? "contrato: el agente de bk toma el candado como primer paso"
  mencion docs/agents/subagent-contract.md "\`bk done\` releases it" "\`bk done\` lo suelta"; tap_check $? "contrato: bk done suelta el candado"
  mencion .claude/skills/orchestrate/SKILL.md "\`bk run\` releases the lock" "\`bk run\` suelta el candado"; tap_check $? "orchestrate: bk run suelta el candado"
  mencion .claude/skills/review-pr/SKILL.md "created by \`bk run\`" "creado por \`bk run\`"; tap_check $? "review-pr: un worktree creado por bk run lo tiene el agente de bk"
fi
if [ "$CHICO" = 1 ]; then tap_skip "implement-issue: el agente de bk toma el candado al empezar" "proyecto chico (mode: small): su implement-issue no trae la parte de bk"
else mencion .claude/skills/implement-issue/SKILL.md "scripts/agents/worktree-lock.sh claim" "scripts/agents/worktree-lock.sh claim"; tap_check $? "implement-issue: el agente de bk toma el candado al empezar"; fi
if [ -f "$RAIZ/docs/agents/subagent-contract.es.md" ]; then grep -qF -- "primer paso es tomarlo con \`scripts/agents/worktree-lock.sh claim" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): el agente de bk toma el candado como primer paso"; else tap_skip "contrato (es): el agente de bk toma el candado como primer paso" "no existe docs/agents/subagent-contract.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/skills/orchestrate/SKILL.es.md" ]; then grep -qF -- "\`bk run\` suelta el candado" "$RAIZ/.claude/skills/orchestrate/SKILL.es.md"; tap_check $? "orchestrate (es): bk run suelta el candado"; else tap_skip "orchestrate (es): bk run suelta el candado" "no existe .claude/skills/orchestrate/SKILL.es.md en este proyecto"; fi
if [ -f "$RAIZ/.claude/skills/review-pr/SKILL.es.md" ]; then grep -qF -- "creado por \`bk run\`" "$RAIZ/.claude/skills/review-pr/SKILL.es.md"; tap_check $? "review-pr (es): un worktree creado por bk run lo tiene el agente de bk"; else tap_skip "review-pr (es): un worktree creado por bk run lo tiene el agente de bk" "no existe .claude/skills/review-pr/SKILL.es.md en este proyecto"; fi
if [ "$CHICO" = 1 ]; then tap_skip "implement-issue (es): el agente de bk toma el candado al empezar" "proyecto chico (mode: small): su implement-issue no trae la parte de bk"
elif [ -f "$RAIZ/.claude/skills/implement-issue/SKILL.es.md" ]; then grep -qF -- "scripts/agents/worktree-lock.sh claim" "$RAIZ/.claude/skills/implement-issue/SKILL.es.md"; tap_check $? "implement-issue (es): el agente de bk toma el candado al empezar"; else tap_skip "implement-issue (es): el agente de bk toma el candado al empezar" "no existe .claude/skills/implement-issue/SKILL.es.md en este proyecto"; fi

# 13. #350: el mensaje held nombra la sesión dueña (el pid cruzado con <sesiones>/<pid>.json de Claude Code), así quien lo
# recibe sabe a quién pedirle que lo suelte. Sin ese archivo, el mensaje queda como antes.
rm -f "$GDIR/agent-lock"
mkdir -p "$TMP/sesiones"
printf '{"pid":%s,"name":"chat-duenio","status":"idle"}\n' "$VIVO" >"$TMP/sesiones/$VIVO.json"
export WORKTREE_LOCK_SESSIONS_DIR="$TMP/sesiones"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" claim "$TMP/wt"
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q 'session chat-duenio' <<<"$out"; tap_check $? "sesión dueña: claim held nombra la sesión"
grep -q 'session chat-duenio, idle' <<<"$out"; tap_check $? "sesión dueña: claim held dice si la sesión está quieta"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -q 'session chat-duenio' <<<"$out"; tap_check $? "sesión dueña: status held nombra la sesión"
printf '{"pid":%s,"name":"a\\nheld: falso","status":"idle"}\n' "$VIVO" >"$TMP/sesiones/$VIVO.json"
tap_run out 0 "$LOCK" status "$TMP/wt"
n=$(printf '%s\n' "$out" | wc -l | tr -d ' ')
[ "$n" = 1 ]; tap_check $? "sesión dueña: un nombre con salto de línea no agrega líneas al mensaje"
LOCAL_START=$(LC_ALL=C ps -o lstart= -p "$VIVO" | sed 's/^ *//; s/ *$//')
printf '{"pid":%s,"name":"chat-viejo","status":"idle","procStart":"Thu Jan  1 00:00:00 1970"}\n' "$VIVO" >"$TMP/sesiones/$VIVO.json"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -q 'session chat-viejo' <<<"$out"; [ $? = 1 ]; tap_check $? "sesión dueña: un archivo de otro proceso con el mismo pid (procStart distinto) no nombra la sesión"
printf '{"pid":%s,"name":"chat, idle","status":"busy","procStart":"%s"}\n' "$VIVO" "$LOCAL_START" >"$TMP/sesiones/$VIVO.json"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -q 'session chat idle, busy' <<<"$out"; tap_check $? "sesión dueña: una coma en el nombre no finge el estado"
UTC_START=$(TZ=UTC LC_ALL=C ps -o lstart= -p "$VIVO" | sed 's/^ *//; s/ *$//')
printf '{"pid":%s,"name":"chat-utc","status":"idle","procStart":"%s"}\n' "$VIVO" "$UTC_START" >"$TMP/sesiones/$VIVO.json"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -q 'session chat-utc, idle' <<<"$out"; tap_check $? "sesión dueña: procStart en UTC (como lo escribe Claude Code) nombra la sesión"
printf '{"pid":%s,"name":"chat, idle","status":"busy","procStart":"%s"}\n' "$VIVO" "$LOCAL_START" >"$TMP/sesiones/$VIVO.json"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -qx "held: agente-a (pid $VIVO, since [^,)]*, session chat idle, busy)" <<<"$out"; tap_check $? "sesión dueña: status del propio dueño nombra su sesión"
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b
printf '{"pid":%s,"name":"%s","status":"idle"}\n' "$VIVO" "$(printf 'x%.0s' $(seq 200))" >"$TMP/sesiones/$VIVO.json"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -qE 'session x{60}, idle\)' <<<"$out"; tap_check $? "sesión dueña: un nombre de 200 caracteres queda en 60"
printf '{"pid":%s,"name":"chat-ajeno","status":"idle"}\n' "$$" >"$TMP/sesiones/$VIVO.json"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -q 'session chat-ajeno' <<<"$out"; [ $? = 1 ]; tap_check $? "sesión dueña: un <pid>.json con otro pid adentro no nombra la sesión"
rm -f "$TMP/sesiones/$VIVO.json"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -q "^held: agente-a (pid $VIVO, since [^,)]*); another agent" <<<"$out"; tap_check $? "sin archivo de sesión: el mensaje held queda como antes"
unset WORKTREE_LOCK_SESSIONS_DIR WORKTREE_LOCK_PID WORKTREE_LOCK_AGENT
rm -f "$GDIR/agent-lock"

# 14. #350: una sesión común que siguió implement-issue en un worktree suelta el candado al entregar (paso 9) y al soltar
# el issue. Si no, la sesión queda abierta con el worktree held (los casos de #346 y #347).
# Un proyecto instalado con --lang es tiene SKILL.md en español: los casos de SKILL.md aceptan la frase en cualquiera de los dos.
# seccion <archivo> <encabezado> [<otro encabezado>]: deja en $out la sección desde ese encabezado hasta el siguiente "## ".
seccion() { tap_run out 0 awk -v a="$2" -v b="${3:-$2}" 'index($0, a) == 1 || index($0, b) == 1 {on=1; print; next} on && /^## / {exit} on {print}' "$RAIZ/$1"; }
SK=.claude/skills/implement-issue/SKILL.md
if [ "$CHICO" = 1 ]; then
  for c in "el paso 9 suelta el candado del worktree" "soltar el issue suelta el candado del worktree" "el candado se suelta al final, después de la retro" "un subagente no sigue el paso sin su nombre" "otra ronda toma el candado antes de editar" "al pasar el trabajo a otra sesión, se suelta antes"; do
    tap_skip "implement-issue: $c" "proyecto chico (mode: small): su implement-issue no usa worktrees"
  done
  tap_skip "contrato: held nombra la sesión a la que pedirle que lo suelte" "proyecto chico (mode: small): su implement-issue no usa worktrees"
else
  seccion "$SK" "## 9."
  grep -qF -- "scripts/agents/worktree-lock.sh release <worktree>" <<<"$out"; tap_check $? "implement-issue: el paso 9 suelta el candado del worktree"
  grep -qF -e "after the retro" -e "después de la retro" <<<"$out"; tap_check $? "implement-issue: el candado se suelta al final, después de la retro"
  grep -qF -e "you are not a subagent" -e "no sos un subagente" <<<"$out"; tap_check $? "implement-issue: un subagente no sigue el paso sin su nombre"
  grep -qF -e "before editing anything" -e "antes de editar nada" <<<"$out"; tap_check $? "implement-issue: otra ronda toma el candado antes de editar"
  grep -qF -e "release the lock before handing off" -e "soltá el candado antes de pasarlo" <<<"$out"; tap_check $? "implement-issue: al pasar el trabajo a otra sesión, se suelta antes"
  mencion docs/agents/subagent-contract.md "the session to ask to release it" "la sesión a la que pedirle que lo suelte"; tap_check $? "contrato: held nombra la sesión a la que pedirle que lo suelte"
  seccion "$SK" "## If you have to drop" "## Si hay que soltar"
  grep -qF -- "scripts/agents/worktree-lock.sh release <worktree>" <<<"$out"; tap_check $? "implement-issue: soltar el issue suelta el candado del worktree"
fi
SK=.claude/skills/implement-issue/SKILL.es.md
if [ "$CHICO" = 0 ] && [ -f "$RAIZ/$SK" ]; then
  seccion "$SK" "## 9."
  grep -qF -- "scripts/agents/worktree-lock.sh release <worktree>" <<<"$out"; tap_check $? "implement-issue (es): el paso 9 suelta el candado del worktree"
  grep -qF -- "después de la retro" <<<"$out"; tap_check $? "implement-issue (es): el candado se suelta al final, después de la retro"
  grep -qF -- "no sos un subagente" <<<"$out"; tap_check $? "implement-issue (es): un subagente no sigue el paso sin su nombre"
  grep -qF -- "antes de editar nada" <<<"$out"; tap_check $? "implement-issue (es): otra ronda toma el candado antes de editar"
  grep -qF -- "soltá el candado antes de pasarlo" <<<"$out"; tap_check $? "implement-issue (es): al pasar el trabajo a otra sesión, se suelta antes"
  grep -qF -- "la sesión a la que pedirle que lo suelte" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): held nombra la sesión a la que pedirle que lo suelte"
  seccion "$SK" "## Si hay que soltar"
  grep -qF -- "scripts/agents/worktree-lock.sh release <worktree>" <<<"$out"; tap_check $? "implement-issue (es): soltar el issue suelta el candado del worktree"
else
  for c in "el paso 9 suelta el candado del worktree" "el candado se suelta al final, después de la retro" "un subagente no sigue el paso sin su nombre" "otra ronda toma el candado antes de editar" "soltar el issue suelta el candado del worktree" "al pasar el trabajo a otra sesión, se suelta antes"; do
    tap_skip "implement-issue (es): $c" "no existe SKILL.es.md o proyecto chico"
  done
  tap_skip "contrato (es): held nombra la sesión a la que pedirle que lo suelte" "no existe SKILL.es.md o proyecto chico"
fi
# 15. #356: traspaso explícito. El dueño pasa el candado con handoff: queda reservado para la sesión que recibe el token
# mientras el dueño viva; sin el token, held. El dueño lo puede retomar (claim) o cancelar (release). Sin timeout: un dueño
# vivo que no lo pasa lo sigue teniendo (#267).
rm -f "$GDIR/agent-lock"
unset WORKTREE_LOCK_HANDOFF
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" handoff "$TMP/wt"
grep -qx "free" <<<"$out"; tap_check $? "traspaso: handoff sin candado dice free"
tap_run out 0 "$LOCK" claim "$TMP/wt"
tap_run out 0 "$LOCK" handoff "$TMP/wt"
grep -qE '^handed-off: [0-9a-f]{32}$' <<<"$out"; tap_check $? "traspaso: handoff del dueño imprime handed-off y el token"
TOKEN=${out#handed-off: }
leer; grep -qx "pid=$VIVO" <<<"$LK"; tap_check $? "traspaso: el candado sigue con el dueño hasta que lo reclamen"
tap_run out 0 "$LOCK" status "$TMP/wt"
grep -q "^held: agente-a (pid $VIVO, since [^)]*); handed over at " <<<"$out"; tap_check $? "traspaso: status del dueño dice que lo pasó"
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: claim sin token dice held"
grep -qF "handed over" <<<"$out"; tap_check $? "traspaso: el held sin token dice que fue pasado"
grep -qF -- "$TOKEN" <<<"$out"; [ $? = 1 ]; tap_check $? "traspaso: el held no muestra el token"
leer; grep -qx "pid=$VIVO" <<<"$LK"; tap_check $? "traspaso: claim sin token no pisa el candado"
export WORKTREE_LOCK_HANDOFF=0123456789abcdef0123456789abcdef
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: claim con otro token dice held"
export WORKTREE_LOCK_HANDOFF=""
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: claim con token vacío dice held"
export WORKTREE_LOCK_HANDOFF=$TOKEN
tap_run out 0 "$LOCK" release "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: release de otro, aun con el token, dice held"
leer; grep -qx "pid=$VIVO" <<<"$LK"; tap_check $? "traspaso: release de otro no borra el candado"
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; tap_check $? "traspaso: claim con el token lo toma aunque el dueño viva"
leer; grep -qx "pid=$$" <<<"$LK"; tap_check $? "traspaso: el candado queda con la sesión que siguió"
leer; grep -q '^handoff=' <<<"$LK"; [ $? = 1 ]; tap_check $? "traspaso: el candado nuevo no trae la reserva"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-b' <<<"$out"; tap_check $? "traspaso: el token sirve una sola vez"
unset WORKTREE_LOCK_HANDOFF
# El dueño lo retoma: el token viejo ya no sirve.
rm -f "$GDIR/agent-lock"
tap_run out 0 "$LOCK" claim "$TMP/wt"
tap_run out 0 "$LOCK" handoff "$TMP/wt"
TOKEN=${out#handed-off: }
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; tap_check $? "traspaso: el dueño lo retoma con claim"
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b WORKTREE_LOCK_HANDOFF=$TOKEN
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: retomado, el token viejo no sirve"
# Un segundo handoff cambia el token.
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
unset WORKTREE_LOCK_HANDOFF
tap_run out 0 "$LOCK" handoff "$TMP/wt"
T1=${out#handed-off: }
tap_run out 0 "$LOCK" handoff "$TMP/wt"
T2=${out#handed-off: }
[ "$T1" != "$T2" ]; tap_check $? "traspaso: otro handoff da otro token"
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b WORKTREE_LOCK_HANDOFF=$T1
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: el token de un handoff anterior no sirve"
# El dueño lo cancela con release.
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
unset WORKTREE_LOCK_HANDOFF
tap_run out 0 "$LOCK" release "$TMP/wt"
grep -qx "released" <<<"$out"; tap_check $? "traspaso: el dueño lo cancela con release"
# Otro no puede pasar un candado ajeno.
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" claim "$TMP/wt"
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b
tap_run out 0 "$LOCK" handoff "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: handoff de otro dice held"
leer; grep -q '^handoff=' <<<"$LK"; [ $? = 1 ]; tap_check $? "traspaso: handoff de otro no deja reserva"
# Un token vacío nunca sirve, aunque la reserva sea el hash de la cadena vacía.
cat >"$GDIR/agent-lock" <<LK
pid=$VIVO
start=$(TZ=UTC LC_ALL=C ps -o lstart= -p "$VIVO" | sed 's/^ *//; s/ *$//')
agent=agente-a
since=2026-01-01T00:00:00Z
handoff=e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
LK
export WORKTREE_LOCK_HANDOFF=""
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: un token vacío no toma una reserva con el hash de la cadena vacía"
unset WORKTREE_LOCK_HANDOFF
# El candado guarda el hash del token, no el token: leerlo no alcanza para tomarlo.
rm -f "$GDIR/agent-lock"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" claim "$TMP/wt"
tap_run out 0 "$LOCK" handoff "$TMP/wt"
TOKEN=${out#handed-off: }
leer; grep -qF -- "$TOKEN" <<<"$LK"; [ $? = 1 ]; tap_check $? "traspaso: el candado no guarda el token en claro"
leer; R=$(sed -n 's/^handoff=//p' <<<"$LK")
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b WORKTREE_LOCK_HANDOFF=$R
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: lo que guarda el candado no sirve como token"
export WORKTREE_LOCK_HANDOFF=$TOKEN
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; tap_check $? "traspaso: con el hash guardado, el token sigue tomándolo"
unset WORKTREE_LOCK_HANDOFF
# Un nombre de agente con salto de línea no planta una reserva en el candado. Lo plantado es el sha256 de "conocido" (lo
# que guarda un handoff de verdad), así que sin la limpieza del nombre "conocido" sí tomaría el candado.
rm -f "$GDIR/agent-lock"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=$'agente-a\nhandoff=01eb334f2a23594ec6b1bb6f1d85a648e4e81a99e7e2b676dd57c1cb4b9b3dc1'
tap_run out 0 "$LOCK" claim "$TMP/wt"
leer; grep -qx 'handoff=01eb334f2a23594ec6b1bb6f1d85a648e4e81a99e7e2b676dd57c1cb4b9b3dc1' <<<"$LK"; [ $? = 1 ]; tap_check $? "traspaso: un nombre con salto de línea no planta una reserva"
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b WORKTREE_LOCK_HANDOFF=conocido
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; [ $? = 1 ]; tap_check $? "traspaso: la reserva plantada con el nombre no se toma"
unset WORKTREE_LOCK_HANDOFF
# Sin sha256sum ni shasum no hay hash: un token no toma un candado vivo (aunque no tenga reserva) y handoff falla en vez
# de imprimir un token que no reservó nada. El PATH falso tiene todos los programas del PATH menos sha*sum*.
mkdir -p "$TMP/nohash"
IFS=: read -ra DIRS <<<"$ORIG_PATH"
for d in "${DIRS[@]}"; do
  for f in "$d"/*; do
    b=${f##*/}
    case "$b" in sha*sum*) continue ;; esac
    if [ -x "$f" ] && [ ! -e "$TMP/nohash/$b" ]; then ln -s "$f" "$TMP/nohash/$b"; fi
  done
done
rm -f "$GDIR/agent-lock"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" claim "$TMP/wt"
export WORKTREE_LOCK_PID=$$ WORKTREE_LOCK_AGENT=agente-b
tap_run out 0 env PATH="$TMP/nohash" WORKTREE_LOCK_HANDOFF=cualquiera "$LOCK" claim "$TMP/wt"
grep -q '^held: agente-a' <<<"$out"; tap_check $? "traspaso: sin herramienta de hash, un token no toma un candado sin reserva"
leer; grep -qx "pid=$VIVO" <<<"$LK"; tap_check $? "traspaso: sin herramienta de hash, el candado sigue con el dueño"
rm -f "$GDIR/agent-lock"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" claim "$TMP/wt"
tap_run out 64 env PATH="$TMP/nohash" "$LOCK" handoff "$TMP/wt"
grep -q '^handed-off:' <<<"$out"; [ $? = 1 ]; tap_check $? "traspaso: sin herramienta de hash, handoff no da un token"
leer; grep -q '^handoff=' <<<"$LK"; [ $? = 1 ]; tap_check $? "traspaso: sin herramienta de hash, handoff no deja reserva"
# Pasado y con el dueño muerto: stale, como cualquier candado de un dueño muerto.
cat >"$GDIR/agent-lock" <<LK
pid=$MUERTO
start=Thu Jan  1 00:00:00 1970
agent=agente-a
since=2026-01-01T00:00:00Z
handoff=$T2
handoff_since=2026-01-01T00:00:00Z
LK
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; tap_check $? "traspaso: pasado y con el dueño muerto, claim sin token lo toma"
# release y handoff también esperan al mutex: un claim con el token puede estar reemplazando el candado.
rm -f "$GDIR/agent-lock"
export WORKTREE_LOCK_PID=$VIVO WORKTREE_LOCK_AGENT=agente-a
tap_run out 0 "$LOCK" claim "$TMP/wt"
grep -qx "claimed" <<<"$out"; tap_check $? "traspaso: el dueño toma el candado antes de probar el mutex"
printf 'pid=%s\n' "$VIVO" >"$GDIR/agent-lock.mutex"
tap_run out 64 "$LOCK" release "$TMP/wt"
[ -f "$GDIR/agent-lock" ]; tap_check $? "traspaso: con el mutex vivo, release no borra el candado"
rm -f "$GDIR/agent-lock.mutex"
tap_run out 0 "$LOCK" claim "$TMP/wt"
printf 'pid=%s\n' "$VIVO" >"$GDIR/agent-lock.mutex"
tap_run out 64 "$LOCK" handoff "$TMP/wt"
leer; grep -qx "pid=$VIVO" <<<"$LK"; tap_check $? "traspaso: con el mutex vivo, el candado sigue ahí para handoff"
leer; grep -q '^handoff=' <<<"$LK"; [ $? = 1 ]; tap_check $? "traspaso: con el mutex vivo, handoff no reescribe el candado"
rm -f "$GDIR/agent-lock.mutex"
unset WORKTREE_LOCK_PID WORKTREE_LOCK_AGENT
rm -f "$GDIR/agent-lock"

# 16. #356: los skills y el contrato dicen cómo pasar el candado a la sesión que sigue (handoff y WORKTREE_LOCK_HANDOFF).
if [ "$CHICO" = 1 ]; then
  for c in "implement-issue: al pasar el trabajo, handoff pasa el candado" "implement-issue: la sesión que sigue lo toma con el token" "implement-issue: después de un handoff no se suelta al final" "review-pr: un worktree pasado no se toma sin el token" "contrato: handoff pasa el candado"; do
    tap_skip "$c" "proyecto chico (mode: small): su implement-issue no usa worktrees"
  done
else
  seccion .claude/skills/implement-issue/SKILL.md "## 9."
  grep -qF -- "scripts/agents/worktree-lock.sh handoff <worktree>" <<<"$out"; tap_check $? "implement-issue: al pasar el trabajo, handoff pasa el candado"
  grep -qF -- "WORKTREE_LOCK_HANDOFF=<token> scripts/agents/worktree-lock.sh claim <worktree>" <<<"$out"; tap_check $? "implement-issue: la sesión que sigue lo toma con el token"
  grep -qF -e "do not release it at the end" -e "no lo sueltes al final" <<<"$out"; tap_check $? "implement-issue: después de un handoff no se suelta al final"
  grep -qF -- "handed over" "$RAIZ/.claude/skills/review-pr/SKILL.md"; tap_check $? "review-pr: un worktree pasado no se toma sin el token"
  grep -qF -- "worktree-lock.sh handoff" "$RAIZ/docs/agents/subagent-contract.md"; tap_check $? "contrato: handoff pasa el candado"
fi
if [ "$CHICO" = 0 ] && [ -f "$RAIZ/.claude/skills/implement-issue/SKILL.es.md" ]; then
  seccion .claude/skills/implement-issue/SKILL.es.md "## 9."
  grep -qF -- "scripts/agents/worktree-lock.sh handoff <worktree>" <<<"$out"; tap_check $? "implement-issue (es): al pasar el trabajo, handoff pasa el candado"
  grep -qF -- "WORKTREE_LOCK_HANDOFF=<token> scripts/agents/worktree-lock.sh claim <worktree>" <<<"$out"; tap_check $? "implement-issue (es): la sesión que sigue lo toma con el token"
  grep -qF -- "no lo sueltes al final" <<<"$out"; tap_check $? "implement-issue (es): después de un handoff no se suelta al final"
  grep -qF -- "handed over" "$RAIZ/.claude/skills/review-pr/SKILL.es.md"; tap_check $? "review-pr (es): un worktree pasado no se toma sin el token"
  grep -qF -- "worktree-lock.sh handoff" "$RAIZ/docs/agents/subagent-contract.es.md"; tap_check $? "contrato (es): handoff pasa el candado"
else
  for c in "implement-issue (es): al pasar el trabajo, handoff pasa el candado" "implement-issue (es): la sesión que sigue lo toma con el token" "implement-issue (es): después de un handoff no se suelta al final" "review-pr (es): un worktree pasado no se toma sin el token" "contrato (es): handoff pasa el candado"; do
    tap_skip "$c" "no existe SKILL.es.md o proyecto chico"
  done
fi

# 8. El modelo de worktrees de ADR-008 (#378): el reviewer crea su worktree en <repo>-wt/review-<pr>-<sufijo> y lo borra con
# `git worktree remove`; ningún skill, agente ni script del kit crea un worktree fuera de <repo>-wt (develop, <N>, <N>-test, review-*).
# fuera_del_modelo <raiz>: deja en $out las líneas `archivo:línea: texto` con el comando `worktree add <destino>` cuyo destino no es
# <repo>-wt/... ni la variable $WT o $TEST de prepare.sh. Une las líneas que terminan en \ y salta las banderas (-q, --detach, -b <rama>);
# mira el destino, no la línea entera (un `# ver -wt/` al final o un "$WT" de segundo argumento no lo salvan). Una mención en prosa
# ("`worktree add`" de una regla) no es un comando. Recorre todo el repo menos .git, docs/decisions (historia) y los test-* / test_*
# (crean worktrees sueltos de prueba). find -exec y awk terminan siempre con 0 (con LC_ALL=C: el corpus de red.sh trae bytes que no son UTF-8).
AWK_MODELO='
function mira(l, n,   r) {
  if (l !~ /worktree add +[^ `]/) return
  r = l; sub(/^.*worktree add/, "", r)
  while (match(r, /^ +(-b +[^ ]+|--?[A-Za-z][A-Za-z-]*)/)) r = substr(r, RLENGTH + 1)
  if (r ~ /^ *"?\$(WT|TEST)"?( |$)/ || r ~ /^ *"?[^" ]*-wt\// || r ~ /^ *"\$\(dirname "\$[a-z]+"\)\/\$\(basename "\$[a-z]+"\)-wt\//) return
  print FILENAME ":" n ": " l
}
FNR == 1 { acum = ""; ini = 1 }
{ if (acum == "") ini = FNR; acum = acum $0
  if (acum ~ /\\$/) { sub(/\\$/, " ", acum); next }
  mira(acum, ini); acum = "" }
END { if (acum != "") mira(acum, ini) }'
fuera_del_modelo() {
  out=$(find "$1" \( -name .git -o -path '*/docs/decisions' \) -prune -o -type f ! -name 'test-*' ! -name 'test_*' ! -name '*.pyc' -exec env LC_ALL=C awk "$AWK_MODELO" {} +)
}
if [ "$CHICO" = 1 ]; then
  for c in "reviewer: el worktree de revisión va en <repo>-wt/review-<pr>-<sufijo>" "reviewer: borra su worktree de revisión con git worktree remove" "reviewer (es): el worktree de revisión va en <repo>-wt/review-<pr>-<sufijo>" "reviewer (es): borra su worktree de revisión con git worktree remove"; do
    tap_skip "$c" "$SIN"
  done
else
  mencion .claude/agents/reviewer.md "-wt/review-<pr>-<suffix>" "-wt/review-<pr>-<sufijo>"; tap_check $? "reviewer: el worktree de revisión va en <repo>-wt/review-<pr>-<sufijo>"
  mencion .claude/agents/reviewer.md "git worktree remove" "git worktree remove"; tap_check $? "reviewer: borra su worktree de revisión con git worktree remove"
  if [ -f "$RAIZ/.claude/i18n/agents/reviewer.es.md" ]; then
    grep -qF -- "-wt/review-<pr>-<sufijo>" "$RAIZ/.claude/i18n/agents/reviewer.es.md"; tap_check $? "reviewer (es): el worktree de revisión va en <repo>-wt/review-<pr>-<sufijo>"
    grep -qF -- "git worktree remove" "$RAIZ/.claude/i18n/agents/reviewer.es.md"; tap_check $? "reviewer (es): borra su worktree de revisión con git worktree remove"
  else
    tap_skip "reviewer (es): el worktree de revisión va en <repo>-wt/review-<pr>-<sufijo>" "no existe .claude/i18n/agents/reviewer.es.md en este proyecto"
    tap_skip "reviewer (es): borra su worktree de revisión con git worktree remove" "no existe .claude/i18n/agents/reviewer.es.md en este proyecto"
  fi
fi
fuera_del_modelo "$RAIZ"
[ -z "$out" ]; tap_check $? "kit: ningún skill, agente ni script crea un worktree fuera de <repo>-wt"
# El escáner mismo: un árbol falso con worktrees fuera del modelo, otros dentro y un test suelto.
mkdir -p "$TMP/falso/.claude/agents" "$TMP/falso/.claude/skills/x" "$TMP/falso/scripts/agents" "$TMP/falso/docs/agents"
printf 'git worktree add --detach "$(dirname "$r")/$(basename "$r")-review-1-a" ref\n' >"$TMP/falso/.claude/agents/al-lado.md"
printf 'git worktree add --detach "${TMPDIR:-/tmp}/rev" ref\n' >"$TMP/falso/.claude/skills/x/tmp.sh"
printf 'git worktree add -q "$WT" "$RAMA"\ngit worktree add -q --detach "$TEST" "$punta"\n' >"$TMP/falso/scripts/agents/prepare.sh"
printf 'git worktree add --detach "$(dirname "$m")/$(basename "$m")-wt/review-1-a" ref\n' >"$TMP/falso/docs/agents/bien.md"
printf 'git worktree add -q -b x "$TMP/suelto"\n' >"$TMP/falso/scripts/agents/test-algo.sh"
printf 'el lock de `.git/config` en `worktree add` o en un `git worktree`\n' >"$TMP/falso/.claude/agents/prosa.md"
mkdir -p "$TMP/falso/profiles/p"
printf 'git worktree add /tmp/x # ver ../repo-wt/\n' >"$TMP/falso/.claude/skills/x/coment.sh"
printf 'git worktree add "$(mktemp -d)" "$WT"\n' >"$TMP/falso/.claude/skills/x/mezcla.sh"
printf 'git worktree add --detach \\\n  "$(dirname "$r")/x" ref\n' >"$TMP/falso/.claude/skills/x/barra.sh"
printf 'git worktree add /tmp/p\n' >"$TMP/falso/profiles/p/crea.sh"
printf 'git worktree add -q -b x \\\n  "$WT" origin/main\n' >"$TMP/falso/.claude/skills/x/barra-bien.sh"
fuera_del_modelo "$TMP/falso"
grep -qF -- "al-lado.md" <<<"$out"; tap_check $? "escáner: un worktree al lado del repo es del modelo afuera"
grep -qF -- "tmp.sh" <<<"$out"; tap_check $? "escáner: un worktree en TMPDIR es del modelo afuera"
! grep -qE -- "prepare.sh|bien.md|test-algo.sh" <<<"$out"; tap_check $? "escáner: lo que va a <repo>-wt, a las variables de prepare.sh o está en un test no es del modelo afuera"
! grep -qF -- "prosa.md" <<<"$out"; tap_check $? "escáner: una mención en prosa de worktree add no es un comando"
grep -qF -- "coment.sh" <<<"$out"; tap_check $? "escáner: un comentario con -wt/ al final no salva a un worktree afuera"
grep -qF -- "mezcla.sh" <<<"$out"; tap_check $? "escáner: la variable del modelo como segundo argumento no salva a un worktree afuera"
grep -qF -- "barra.sh" <<<"$out"; tap_check $? "escáner: un destino en la línea de continuación se mira"
grep -qF -- "crea.sh" <<<"$out"; tap_check $? "escáner: un worktree creado fuera de .claude, scripts y docs/agents se mira"
! grep -qF -- "barra-bien.sh" <<<"$out"; tap_check $? "escáner: una continuación que va a la variable del modelo no se marca"
# review-pr dice cómo hallar el checkout principal (un worktree como <repo>-wt/375 no es el <repo>).
if [ "$CHICO" = 1 ]; then
  tap_skip "review-pr: halla el checkout principal con worktree list --porcelain" "$SIN"
else
  grep -qF -- "worktree list --porcelain" "$RAIZ/.claude/skills/review-pr/SKILL.md"; tap_check $? "review-pr: halla el checkout principal con worktree list --porcelain"
fi
if [ -f "$RAIZ/.claude/skills/review-pr/SKILL.es.md" ]; then
  grep -qF -- "worktree list --porcelain" "$RAIZ/.claude/skills/review-pr/SKILL.es.md"; tap_check $? "review-pr (es): halla el checkout principal con worktree list --porcelain"
else
  tap_skip "review-pr (es): halla el checkout principal con worktree list --porcelain" "no existe .claude/skills/review-pr/SKILL.es.md en este proyecto"
fi
tap_done
