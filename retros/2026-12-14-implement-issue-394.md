---
skill: implement-issue
issue: 394
pr: 403
area: infra
paths: scripts/agents/install-encargado.sh, scripts/agents/test-install-encargado.sh, docs/agents-map.json, profiles/small/DELETE, .claude/skills/encargado, CHANGELOG.md
date: 2026-12-14
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: session
---
**Deviations:** ninguna en el orden: rojo (`70ec412`, 17 casos), verde, y después los casos del hook en un commit aparte. Esos casos esperan el exit 2 del hook, y `tap_run` esperando 2 está prohibido en el rojo. Probé cada caso nuevo con 16 mutaciones. Dos cosas que me costaron en el rojo: `cmp` sobre un archivo que no existe sale con 2 y es una caída (la cambié por una comparación en Python), y un `n=$(grep -c …)` es una forma prohibida.

**Decisions not covered:** códigos de salida del instalador sin 1 ni 2 (64, 65, 66, 73), para que los tests puedan distinguir una falla de una caída con `tap_run`. Comillas dobles con escape en vez de `shlex.quote` para la ruta del hook. Sumé el instalador a las rutas sensibles `infra` del mapa. La sección de `SOUL.md` va en inglés. La vuelta atrás de un paso tardío no tiene un test directo; está explicado en el PR.

**What the review found:** `/code-review` encontró 7 cosas que la primera pasada no vio:
- La vuelta atrás era falsa: si fallaba un paso tardío, borraba la skill vieja y el mensaje decía «nada a medias».
- Una marca de fin suelta en `SOUL.md` duplicaba la sección, y `--project` podía meter marcas.
- Un `SOUL.md` que no es UTF-8 salía con un traceback y exit 1.
- El instalador no estaba en las rutas sensibles del mapa.
- Si fallaba `git rev-parse`, pasaba el chequeo de worktree.
- El caso de `chmod` falla si se corre como root.
- Los bloqueos en la casa no dejan su evento de aprendizaje: quedó en #402.

`/security-review` no se pudo usar, porque revisaría la rama de la sesión y no la del worktree; la hice a mano.

**Proposal:** la skill podría decir qué hacer cuando `/security-review` no sirve porque la sesión está en otro checkout. Hoy dice «if available», y está disponible pero revisa otra rama.
