# ADR-008 — Worktrees por épica, develop y test

## Estado

Propuesto (2026-11-29). Se acepta al mergear el PR de lautioliver/barrilete-kit#375.

Origen: lautioliver/barrilete-kit#375, épica lautioliver/barrilete-kit#374.

Decidido por @lautioliver en el chat (2026-11-29):
- Un worktree por épica, trabajado en serie, que se borra al cerrar la épica (D2).
- Las issues sueltas y los hotfix se trabajan en un worktree fijo llamado `develop` (D1).
- Lo que se sube desde `develop/` va a la rama base del proyecto por PR: el agente nunca pushea una rama troncal y `guardrails.py` no cambia (D1).
- Un worktree aparte para correr la suite completa, que queda hasta que cierra la épica (D3).
- La carpeta `develop/` sigue la rama base que fijó la instalación (`<BASE_BRANCH>`), sin detectar nada nuevo (D1).
- El release y el hotfix siguen como los define `git-workflow`; este ADR no los cambia (D5).
- El worktree de revisión pasa a `<repo>-wt/review-<pr>/` y lo borra el revisor al terminar (D4).

El objetivo: tener ordenado lo que crean los agentes y poder limpiarlo rápido, sin worktrees ni chats sueltos.

## Contexto

- `prepare.sh --worktree` crea un worktree por issue en `<repo>-wt/<n>` (o `<n>-<desc>`), desde `BASE`.
- `.claude/skills/orchestrate/cleanup.sh` borra `<repo>-wt/<n>` cuando el issue cierra, salvo que su rama tenga un PR abierto.
- `.claude/agents/reviewer.md` crea `<repo>-review-<pr>-<sufijo>` al lado del repo y no lo borra. En una limpieza a mano del 2026-11-29 aparecieron worktrees de revisión huérfanos, copias parciales y archivos sueltos dentro de `<repo>-wt/` (lautioliver/barrilete-kit#373).
- Con un worktree por issue, el número de carpetas crece con cada issue, y una carpeta que no es un worktree registrado no tiene a quién preguntarle si sobra.
- La rama base la fija `init-template.sh` (`<BASE_BRANCH>`, `<BRANCH_RULE>`): `main`, o `develop` con el bloque de releases de `git-workflow`.

## Decisión

1. **D1. `<repo>-wt/develop/` para las issues sueltas y los hotfix.** Es un worktree fijo: no se borra. Cada issue (o hotfix) tiene su rama corta (`claude/<n>-…`, `hotfix/<n>-…`) y se trabaja ahí, una a la vez: lo cuida el candado de `scripts/agents/worktree-lock.sh`, y una segunda sesión falla con aviso y dice quién lo tiene. La rama de cada issue sale de la rama base del proyecto (`<BASE_BRANCH>`) y su PR va a esa rama: con base `develop`, a `develop`; con base `main`, a `main`. La carpeta se llama `develop` en los dos casos. El agente nunca pushea la rama base.
2. **D2. `<repo>-wt/<N>/` para la épica #N.** Un solo worktree para todos los sub-issues de la épica, trabajados en serie. Se borra cuando la épica cierra. Usa el mismo formato que hoy usa un issue, así que lo que ya lee la carpeta (por ejemplo, la épica de un chat en bk) lo reconoce.
3. **D3. `<repo>-wt/<N>-test/` para la suite completa.** Un worktree aparte para correr la suite que no entra en el ciclo normal (por ejemplo, la de la API), creado desde el worktree de la épica y con la referencia a él anotada. Queda hasta que cierra la épica y se borra con ella.
4. **D4. `<repo>-wt/review-<pr>/` para revisar.** El revisor crea ahí su worktree y lo borra al terminar, con `git worktree remove`. Reemplaza a `<repo>-review-<pr>-<sufijo>` al lado del repo.
5. **D5. El release y el hotfix no cambian.** Siguen el bloque de releases de `git-workflow`: `develop` → `release/vX.Y.Z` → PR a `main` → tag → vuelta a `develop`; el hotfix sale de `main`, va a `main` y siempre vuelve a `develop`. Lo único nuevo es que el hotfix se trabaja en `develop/` (D1). Un agente no corta releases, no mergea a `main` ni crea tags sin un pedido explícito.
6. **D6. Todo lo demás en `<repo>-wt/` es suelto.** Lo que no es `develop/`, `<N>/` de una épica abierta, `<N>-test/` de una épica abierta ni `review-<pr>/` se avisa como suelto (en bk, `bk sueltos`) y `cleanup.sh --delete` lo limpia. Nunca se borra un worktree con cambios sin commitear o con commits sin pushear, y `develop/` nunca se borra.
7. **D7. Lo descartable no va en `<repo>-wt/`.** Borradores, cuerpos de PR y respaldos van en `$TMPDIR` (lautioliver/barrilete-kit#373).

## Consecuencias

- La cantidad de worktrees queda acotada: uno fijo, uno (o dos con el de test) por épica abierta y los de revisión en curso.
- Limpiar es mirar el estado de las épicas, no el de cada issue.
- Las issues sueltas ya no corren en paralelo entre sí: comparten `develop/`. Para trabajar varias a la vez, se agrupan en una épica.
- Los sub-issues de una épica se trabajan uno detrás de otro en el mismo worktree. `/orchestrate` ya no reparte sub-issues de una misma épica en paralelo.
- Los worktrees `<repo>-wt/<n>` de issues ya empezados siguen valiendo hasta que cierra su issue.
- Los proyectos en 0.9 reciben el cambio al actualizar el kit.

Lo implementan: `prepare.sh` (lautioliver/barrilete-kit#376), `cleanup.sh` (lautioliver/barrilete-kit#377), la regla y `reviewer.md` (lautioliver/barrilete-kit#378) y, en bk, lautioliver/barrilete-workspace#79 y #80.

## Alternativas descartadas

- **Un worktree por issue, como hoy.** Deja una carpeta por issue y la limpieza depende de cada una.
- **Un worktree por sub-issue dentro de la carpeta de la épica (`<N>/<n>`).** Mantiene el paralelismo, pero vuelve a multiplicar las carpetas.
- **Detectar `origin/develop` con `git ls-remote`.** Duplica la rama base que ya fija la instalación y agrega una llamada de red a cada `prepare.sh`.
- **Que el agente pushee directo a `develop`.** Obliga a aflojar `guardrails.py`, que frena el push a cualquier rama troncal en todos los proyectos.
- **Borrar el worktree de test al terminar la suite.** La persona prefirió que quede hasta cerrar la épica, para volver a correrla sin recrearlo.
