---
skill: implement-issue
issue: 393
pr: 399
area: infra
paths: .claude/skills/encargado, docs/agents-map.json, profiles/small/DELETE, README.md, docs/README.md, scripts/agents/test-agents.sh, docs/decisions/kit/ADR-009-encargado-an-orca-bot-per-project.md
date: 2026-12-14
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: session
---
**Deviations:**
- Lancé `test-init` en segundo plano y después seguí editando, así que esa corrida mezcló archivos; la corté y la repetí.
- Corrí `bk` sin argumentos para ver su ayuda y abrió una ventana de Herdr. Hay que usar `bk help`.
- Dos corridas de `test-init` fallaron por tests de otras partes que fijan texto exacto: la lista de skills del hub y la forma de `worktree add`. No los busqué antes de escribir.

**Decisions not covered:**
- El cuerpo del issue era anterior al ADR y chocaba en tres puntos (soltar el candado o pasarlo con handoff, escalate, rotación); la persona eligió seguir el ADR.
- El ADR pedía verificar el traspaso del candado antes de que el #393 dependiera de él, pero el piloto que lo verifica va después. Lo verifiqué con un worker real, con el "sí" de la persona.
- Decidí por mi cuenta, y queda para que lo mire el revisor:
  - el "sí" de una tanda cubre sus revisiones;
  - los workers son siempre `--agent claude`;
  - la revisión exige un `<root>` limpio y en `origin/<base>`;
  - la skill entra en las rutas sensibles `agents`.

**What the review found:** `/code-review` dio 9 hallazgos y todos eran reales:
- Dos issues que comparten worktree en el mismo turno: la segunda retomaba el candado antes del claim del worker.
- Lo pendiente de la tanda no se anotaba en ningún lado.
- El revisor podía correr scripts desde un checkout sin verificar.
- Un provider que no es Claude tenía el candado sin verificar.
- No se revisaba la salida de `handoff`.
- El tope se contaba una sola vez.
- `status` fallaba en carpetas sueltas.
- Faltaban las listas de skills y el test de la ruta sensible.

**Proposal:**
- Antes de agregar una skill, buscar con `git grep` los tests que fijan listas de skills o formas de comandos (`test-bitacora-add.sh`, el escáner de `test-worktree-lock.sh`), y no enterarse en `test-init`.
- Cuando un skill de procedimiento depende de una verificación pendiente de un ADR, hacerla en el paso 2.
