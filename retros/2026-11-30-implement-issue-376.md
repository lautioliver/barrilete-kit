---
skill: implement-issue
issue: 376
pr: 381
area: infra
paths: .claude/skills/implement-issue/prepare.sh, .claude/skills/implement-issue/test-prepare.sh, .claude/skills/orchestrate/SKILL.md, docs/github-naming-convention.md
date: 2026-11-30
skill_sha: 27d1c0d53ef7701cb3498a247d275fd65385fbbe
model: opus
role: session
---
**Deviations:** dos rojos (ea710f8 y 13dc2e6) en vez de uno: los hallazgos de /code-review pedían casos nuevos. El trabajo se partió en dos sesiones con `bk handoff`. `/security-review` no se corrió: queda pendiente para la persona y está dicho en el PR. Tres caminos quedaron sin test (404 vs 502 de /parent, worktree por symlink, worktree de --name): antes del arreglo salen con 1, y un rojo con salida 1 está prohibido.
**Decisions not covered:** el issue pedía un criterio "sin red" que choca con el ADR-008 (no usa ls-remote); lo decidió la persona. La persona también eligió el nombre `claude/hotfix/<n>-…`, que el ADR no fija (#378 puede enmendar D1). La rama quedó 39 commits atrás de main y el conflicto en SKILL implement-issue (texto del handoff del candado, #356) frenó el CI principal hasta hacer el merge.
**What the review found:** /code-review encontró que el hotfix no se retomaba sin el flag, que --done no miraba los commits sin pushear, que /parent no distinguía 404 de error, que es_worktree no resolvía symlinks (`pwd -P`) y que el worktree de --name se cambiaba de rama. En orchestrate, la frase "sale con 75, lanzá el segundo después" nunca se cumple, porque el orquestador suelta el candado antes de lanzar.
**Proposal:** que implement-issue diga que hay que hacer merge de main antes de `gh pr create` si la rama está atrasada y toca skills: un PR en conflicto no corre el CI `docs`, y el chequeo pasa en falso con solo labels y pr-title.
