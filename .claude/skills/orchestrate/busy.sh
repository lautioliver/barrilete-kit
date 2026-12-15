#!/usr/bin/env bash
# Los worktrees de <repo>-wt/ que ocupan un lugar del tope de 3 implementando, que comparten /orchestrate, bk, la
# herramienta subagent de barrilete-pi y el encargado (kit/ADR-009 D3, ADR-004 D5; #397).
# Uso: busy.sh [<root>]   <root>: el checkout o cualquier worktree del repo (por defecto, la carpeta actual)
# Imprime una línea por worktree cuyo candado tiene un agente vivo: "<ruta><TAB>held: <agente> (pid N, since T…)".
# El candado de un proceso muerto (stale) no cuenta. Uno que no se pudo leer sí cuenta, con "unreadable lock": ante la
# duda no se lanza de más. No cuentan el checkout principal ni los worktrees fuera de <repo>-wt/.
# Sale con 0, también si no hay ninguno; 64 si <root> no está en un repo git.
set -uo pipefail
root=${1:-.}
candado="$(cd "$(dirname "$0")/../../.." && pwd)/scripts/agents/worktree-lock.sh"
lista=$(git -C "$root" worktree list --porcelain 2>/dev/null) || { echo "$0: $root is not inside a git repository" >&2; exit 64; }
# El primero de la lista es siempre el checkout principal, se corra desde donde se corra.
principal=""
while IFS= read -r linea; do
  case "$linea" in "worktree "*) w=${linea#worktree } ;; *) continue ;; esac
  [ -n "$principal" ] || { principal=$w; continue; }
  # Un worktree borrado a mano sigue en la lista hasta el prune.
  case "$w" in "$principal-wt/"*) [ -d "$w" ] || continue ;; *) continue ;; esac
  s=$(bash "$candado" status "$w" 2>/dev/null </dev/null)
  case "$s" in free|stale) ;; held:*) printf '%s\t%s\n' "$w" "$s" ;; *) printf '%s\tunreadable lock\n' "$w" ;; esac
done <<<"$lista"
exit 0
