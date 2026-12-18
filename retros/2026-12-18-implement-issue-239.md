---
skill: implement-issue
issue: 239
pr: 422
area: infra
paths: scripts/agents/test-base.sh, scripts/agents/test-agents.sh, scripts/agents/test-i18n.sh, scripts/agents/test-tap.sh, scripts/test-init.sh, .claude/skills/implement-issue/test-prepare.sh, .claude/skills/improve-skills/test-retros.sh, .claude/skills/orchestrate/test-orchestrate.sh, docs/agents-map.json
date: 2026-12-18
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: implementer
agent_sha: 9e657c205443d8ccb0b6fbc9fe0cdb56545cb402
---
**Deviations:** No tomé el lock con un token de handoff, porque el prompt del worker de Orca no traía ni worktree ni token. Corrí `prepare.sh 239` en el checkout del worker, que estaba en una rama `lautioliver/claude-239-implement-issue` fuera de la convención, y eso creó `claude/239-…`. Reescribí los mensajes de los commits rojos con filter-branch antes de abrir el PR, porque pasaban los 72 caracteres, y volví a correr red.sh sobre los SHA nuevos. Una corrida de fondo se cortó a los 10 min con test-init a medio camino (status 143), y tuve que repetirla con un timeout más largo.
**Decisions not covered:** (1) Los casos de `GIT_CONFIG_PARAMETERS` heredado solo fallan si la variable viene del entorno. Corrí red.sh con `GIT_CONFIG_PARAMETERS=… red.sh bash` y lo dejé escrito en el PR. El skill no dice cómo declarar un rojo que depende del entorno. (2) Partí el rojo en tres commits, porque test-i18n corre copias de test-agents, test-orchestrate y test-retros, y un solo rojo hacía que la copia anidada se cayera (red.sh lo rechazaba). (3) test-init quedó fuera del rojo, como en el #238, y lo probé por mutación. (4) Sumé `unset GIT_CONFIG_PARAMETERS` a test-base, test-i18n y test-tap, fuera de la lista del comentario, por un hallazgo de /code-review. Lo dejé marcado en el PR para que se pueda revertir.
**What the review found:** /code-review encontró que los tres tests que ya tenían el helper no limpiaban `GIT_CONFIG_PARAMETERS` (un `git -c gc.auto` heredado le gana al helper), que los commits pasaban los 72 caracteres y tenían un scope mezclado, y que el `grep` sobre `config --list` no mira el valor efectivo (eso no se corrigió y quedó propuesto como issue aparte).
**Proposal:** Que el skill diga cómo declarar un rojo que necesita una variable de entorno, o que red.sh acepte un `env:` en el bloque. Que diga también qué hacer cuando un test anidado (test-i18n o test-init) corre otros tests del mismo rojo: hoy hay que descubrirlo corriendo red.sh. Además, la regla `status` de agents-map no lista `git-quiet.sh` aunque test-status lo use, lo que apoya mover el helper a tap_begin.
