---
skill: implement-issue
issue: 392
pr: 398
area: infra
paths: scripts/agents/worker-done.sh, scripts/agents/test-worker-done.sh, .claude/skills/implement-issue, .claude/skills/review-pr, docs/agents/subagent-contract.md, docs/decisions/kit/ADR-009-encargado-an-orca-bot-per-project.md, AGENTS.md
date: 2026-12-14
skill_sha: fe4f7973d564d474c2ec2eb34e108130e1bd3030
model: opus
role: session
---
**Deviations:** pedí la aprobación de las rutas sensibles (skills, AGENTS.es.md) a mitad de camino, después de escribir el código, y no antes de empezar como dice el paso 2. Al principio di por buena la línea "test-install no cambia nada de lo que instala" en el cuerpo del PR sin comprobarlo. Era falsa (el último commit tocaba el script y los skills): volví a correr test-install antes de que nadie revisara.
**Decisions not covered:** el issue y el ADR decían "worker_done", pero Orca 1.4.309 no tiene ese subcomando. Es `send --type worker_done` con `--outcome` obligatorio, y eso lo saqué del preámbulo real con `orca orchestration brief`. El mapeo del outcome y el orden entre soltar el candado y worker_done los decidió la persona; el orden quedó en una enmienda del D10. Para que un criterio de "casos TAP con orca falso" fuera testeable hizo falta un script nuevo (worker-done.sh), y el issue no lo nombraba. El tope de 120 líneas de implement-issue obligó a unir el cierre de Orca con la sección de bk.
**What the review found:** /code-review dio 8 hallazgos y los arreglé todos con su rojo:
- El revisor borraba su worktree y después corría el script de ahí, que además es código del PR sin revisar.
- Le pasaba `--environment local`, que el preámbulo no usa.
- Había casos de bk que no podían fallar.
- El orca falso pisaba el log y no se veía un doble envío; faltaban los casos con un solo ID.
- Un motivo con salto de línea entraba al subject.
- No había `--report-path` para el borrador del revisor.
- Un `held` en el claim llevaba a soltar un candado ajeno.
**Proposal:** en el paso 2 de implement-issue, correr `agents_map.py` sobre los archivos que se van a tocar antes de escribir, y no después: así la pregunta de rutas sensibles sale en el primer mensaje. Cuando el issue nombra un comando de una herramienta externa (worker_done), comprobarlo contra la herramienta real en el paso 2.
