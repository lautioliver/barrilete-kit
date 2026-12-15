---
skill: implement-issue
issue: 397
pr: 408
area: infra
paths: .claude/skills/orchestrate/, .claude/skills/encargado/SKILL.md, packages/pi/lib/subagents.ts
date: 2026-12-15
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: session
---
**Deviations:** le dije a la persona que el issue no tocaba rutas sensibles antes de empezar, mirando el mapa a ojo con una salida cortada; agents_map.py marcó `agents` recién al final. La aprobación quedó pedida en el PR y no antes de escribir código. La regresión de pi se probó a mano: `red` no tiene un stack para `node --test`.
**Decisions not covered:** un script compartido (busy.sh) en vez de repetir la cuenta en cada skill y en pi; un candado ilegible ocupa lugar; la ventana entre soltar el candado y el claim del agente queda como pregunta en el PR.
**What the review found:** 7 hallazgos: candado de un subagente terminado que sigue ocupando lugar, ventana entre lanzar y tomar el candado, revisores restados de más, cwd pedido que ya tiene otro dueño, encargado con una cuenta propia distinta, mensaje de pi que no decía quién tiene el candado, README viejo.
**Proposal:** que agents_map.py acepte rutas como argumento, así el paso 2 puede saber si lo que se va a tocar es sensible antes de que haya un diff. Declarar un stack `red` y un `verify` para packages/pi/test.
