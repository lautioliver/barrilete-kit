# ADR-008 — Worktrees por épica, develop y test

## Estado

Aceptado (2026-11-30). @lautioliver lo aprobó al mergear lautioliver/barrilete-kit#379 el 2026-11-30, D1 a D7 tal como están en 7ba4fe0.

Origen: lautioliver/barrilete-kit#375, épica lautioliver/barrilete-kit#374.

Decidido por @lautioliver en el chat (2026-11-29):
- Un worktree por épica, trabajado en serie, que se borra al cerrar la épica (D2).
- Las issues sueltas y los hotfix se trabajan en un worktree fijo llamado `develop` (D1).
- Lo que se sube desde `develop/` va a la rama base del proyecto por PR: el agente nunca pushea una rama troncal y `guardrails.py` no cambia (D1).
- Un worktree aparte para correr la suite completa, que queda hasta que cierra la épica (D3).
- La carpeta `develop/` sigue la rama base que fijó la instalación (`<BASE_BRANCH>`), sin detectar nada nuevo (D1).
- El release y el hotfix siguen como los define `git-workflow`; este ADR no los cambia (D5).
- El worktree de revisión pasa a `<repo>-wt/` y lo borra el revisor al terminar (D4).

Propuesto por el agente tras la revisión de #379 y confirmado sin cambios por @lautioliver en el chat (2026-11-30):
- El worktree de revisión conserva un sufijo, `review-<pr>-<sufijo>/`, y es suelto cuando su PR cerró (D4, D6).
- El PR de release `release/vX.Y.Z` → `main` se mergea con merge commit, no con squash (D5).
- Dentro de `<N>/`, una rama y un PR por sub-issue, en serie y sin apilar (D2); `<N>-test/` queda con HEAD suelto (D3).
- `develop/` vuelve a HEAD suelto sobre `origin/<base>` al terminar cada issue (D1).

El objetivo: tener ordenado lo que crean los agentes y poder limpiarlo rápido, sin worktrees ni chats sueltos.

## Contexto

- `prepare.sh --worktree` crea un worktree por issue en `<repo>-wt/<n>` (o `<n>-<desc>`), desde `BASE`.
- `.claude/skills/orchestrate/cleanup.sh` borra `<repo>-wt/<n>` cuando el issue cierra, salvo que su rama tenga un PR abierto.
- `.claude/agents/reviewer.md` crea `<repo>-review-<pr>-<sufijo>` al lado del repo y no lo borra. En una limpieza a mano del 2026-11-29 aparecieron worktrees de revisión huérfanos, copias parciales y archivos sueltos dentro de `<repo>-wt/` (lautioliver/barrilete-kit#373).
- Con un worktree por issue, el número de carpetas crece con cada issue, y una carpeta que no es un worktree registrado no tiene a quién preguntarle si sobra.
- La rama base la fija `init-template.sh` (`<BASE_BRANCH>`, `<BRANCH_RULE>`): `main`, o `develop` con el bloque de releases de `git-workflow`.

## Decisión

1. **D1. `<repo>-wt/develop/` para las issues sueltas y los hotfix.** Es un worktree fijo: no se borra. Cada issue (o hotfix) tiene su rama corta (`claude/<n>-…`, `hotfix/<n>-…`) y se trabaja ahí, una a la vez: lo cuida el candado de `scripts/agents/worktree-lock.sh`, y una segunda sesión falla con aviso y dice quién lo tiene. La rama de una issue suelta sale de la rama base del proyecto (`<BASE_BRANCH>`) y su PR va a esa rama: con base `develop`, a `develop`; con base `main`, a `main`. El hotfix es la excepción: sale de `main`, su PR va a `main` y vuelve a `develop` como dice D5, sea cual sea la base. La carpeta se llama `develop` en los dos casos. El agente nunca pushea la rama base. Al terminar una issue (PR abierto), `develop/` vuelve a HEAD suelto sobre `origin/<base>`, así la rama mergeada se puede borrar y la siguiente issue empieza limpia; para arreglar un PR en revisión se vuelve a su rama con el árbol limpio.
2. **D2. `<repo>-wt/<N>/` para la épica #N.** Un solo worktree para todos los sub-issues de la épica, trabajados en serie: una rama y un PR por sub-issue, sin apilar; la rama del sub-issue siguiente se abre en el mismo worktree cuando el PR anterior está mergeado. Se borra cuando la épica cierra. Una épica es un issue con sub-issues en GitHub, el mismo criterio que usa `herdr_epica.py` en bk, así `cleanup.sh` distingue `<N>/` de una épica de `<n>/` de un issue viejo. Usa el mismo formato que hoy usa un issue, así que lo que ya lee la carpeta (por ejemplo, la épica de un chat en bk) lo reconoce.
3. **D3. `<repo>-wt/<N>-test/` para la suite completa.** Un worktree aparte para correr la suite que no entra en el ciclo normal (por ejemplo, la de la API), creado desde el worktree de la épica con HEAD suelto en su punta (una rama no puede estar en dos worktrees), con la ruta del worktree de la épica anotada en el directorio git del worktree de test. `prepare.sh --name test` no tiene que dar este nombre para un issue. Queda hasta que cierra la épica y se borra con ella.
4. **D4. `<repo>-wt/review-<pr>-<sufijo>/` para revisar.** El revisor crea ahí su worktree y lo borra al terminar, con `git worktree remove`. El sufijo evita que dos revisiones del mismo PR choquen, como hace hoy `reviewer.md`. Reemplaza a `<repo>-review-<pr>-<sufijo>` al lado del repo.
5. **D5. El release y el hotfix no cambian.** Siguen el bloque de releases de `git-workflow`: `develop` → `release/vX.Y.Z` → PR a `main` → tag → vuelta a `develop`; el hotfix sale de `main`, va a `main` y siempre vuelve a `develop`. El PR `release/vX.Y.Z` → `main` se mergea con merge commit, no con squash: con squash, `develop` y `main` divergen y cada release trae conflictos. Lo único nuevo es que el hotfix se trabaja en `develop/` (D1). Un agente no corta releases, no mergea a `main` ni crea tags sin un pedido explícito.
6. **D6. Todo lo demás en `<repo>-wt/` es suelto.** Lo que no es `develop/`, `<N>/` de una épica abierta, `<N>-test/` de una épica abierta ni `review-<pr>-<sufijo>/` de un PR abierto se avisa como suelto (en bk, `bk sueltos`) y `cleanup.sh --delete` lo limpia. Nunca se borra un worktree con cambios sin commitear o con commits sin pushear, y `develop/` nunca se borra.
7. **D7. Lo descartable no va en `<repo>-wt/`.** Borradores, cuerpos de PR y respaldos van en `$TMPDIR` (lautioliver/barrilete-kit#373).

## Consecuencias

- La cantidad de worktrees queda acotada: uno fijo, uno (o dos con el de test) por épica abierta y los de revisión en curso.
- Limpiar es mirar el estado de las épicas, no el de cada issue.
- Las issues sueltas ya no corren en paralelo entre sí: comparten `develop/`. Para trabajar varias a la vez, se agrupan en una épica.
- Los sub-issues de una épica se trabajan uno detrás de otro en el mismo worktree. `/orchestrate` (ADR-004) hoy lanza hasta tres implementadores en paralelo, cada uno con su worktree; con este ADR, un segundo implementador sobre la misma épica o sobre `develop/` lo rechaza el candado y espera, y `bk run` (ADR-005) lanza en el worktree que devuelve `prepare.sh`. El paralelismo queda entre épicas distintas.
- `prepare.sh --name` sigue sirviendo para el PR 2 de un issue, pero la carpeta `<n>-<desc>` que crea es suelta según D6.
- Los worktrees `<repo>-wt/<n>` de issues ya empezados siguen valiendo hasta que cierra su issue.
- Los proyectos en 0.9 reciben el cambio al actualizar el kit.

Lo implementan: `prepare.sh` (lautioliver/barrilete-kit#376), `cleanup.sh` (lautioliver/barrilete-kit#377), la regla y `reviewer.md` (lautioliver/barrilete-kit#378) y, en bk, lautioliver/barrilete-workspace#79 y #80.

## Alternativas descartadas

- **Un worktree por issue, como hoy.** Deja una carpeta por issue y la limpieza depende de cada una.
- **Un worktree por sub-issue dentro de la carpeta de la épica (`<N>/<n>`).** Mantiene el paralelismo, pero vuelve a multiplicar las carpetas.
- **Detectar `origin/develop` con `git ls-remote`.** Duplica la rama base que ya fija la instalación y agrega una llamada de red a cada `prepare.sh`.
- **Que el agente pushee directo a `develop`.** Obliga a aflojar `guardrails.py`, que frena el push a cualquier rama troncal en todos los proyectos.
- **Borrar el worktree de test al terminar la suite.** La persona prefirió que quede hasta cerrar la épica, para volver a correrla sin recrearlo.

## Enmienda 2026-11-30

Decidido por @lautioliver en el chat, 2026-11-30, en el trabajo de lautioliver/barrilete-kit#377 (anotado en el issue). El texto aceptado de arriba no se reescribe.

- **D2:** `cleanup.sh` no busca sub-issues para distinguir `<N>/` de una épica de `<n>/` de un issue: borra los dos cuando se cierra su número, así que el resultado es el mismo sin la llamada de más.
- **D6:** un `<n>/` o `<n>-<desc>/` de un issue que sigue abierto no es suelto: no se toca hasta que se cierra el issue (y mientras su rama tenga un PR abierto). Una carpeta cuyo nombre empieza con dígitos pero no es un issue en GitHub (404, por ejemplo `2024-notas/`) es suelta.
- **D6:** además de los cambios sin commitear y los commits sin pushear, `cleanup.sh` nunca borra un worktree con el candado de un agente vivo, y lo vuelve a mirar justo antes de sacar cada uno. Los commits que no están en origin pero son la cabeza de uno de sus PRs cerrados o mergeados (un squash con la rama borrada, una revisión sobre `refs/review`) cuentan como pusheados.

## Enmienda 2026-12-14

Por ADR-009 D11 (lautioliver/barrilete-kit#391, PR #396), aceptado por @lautioliver en el chat. **D4 cambia solo con el encargado:** el encargado crea el `<repo>-wt/review-<pr>-<sufijo>/` del revisor (mismo nombre, lugar y ref `refs/review/<pr>-<sufijo>` que `reviewer.md`) antes de lanzarlo como worker de Orca, porque un worker necesita su worktree al arrancar. El revisor lo sigue borrando, con su ref, al terminar. Sin el encargado, D4 no cambia. El texto aceptado de arriba no se reescribe.
