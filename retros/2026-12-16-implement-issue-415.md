---
skill: implement-issue
issue: 415
pr: 416
area: infra
paths: .mcp.json, .claude/settings.json, scripts/init-template.sh, scripts/test-init.sh, CHANGELOG.md, AGENTS.md, docs/agents-map.json
date: 2026-12-16
skill_sha: 839bf3463100b3a9099bfa8d2440a74aa0a77409
model: opus
role: session
---
**Deviations:** el issue prometía el test en `scripts/test-update.sh`; quedó en `scripts/test-init.sh` (corre los modos completo y chico). El issue se abrió sin mostrar antes el borrador (create-issue paso 7): la persona pidió "abrí el issue" en el chat. La regla `ask` de settings.json entró después del primer `/code-review`, con su propio rojo; ese segundo tramo no pasó por otro `/code-review`. La revisión de seguridad fue a mano, no con `/security-review`.
**Decisions not covered:** que `.mcp.json` sea solo de la plantilla (el init lo borra), mientras la regla `ask` sí viaja a los proyectos, donde no hace nada. Probar un servidor MCP y una regla de permisos con herramientas reales: los settings de una carpeta sin confianza no se aplican en `claude -p`, así que el control negativo necesitó `--allowedTools` para no dar un falso positivo.
**What the review found:** `guardrails.py` solo ve Bash, así que las herramientas MCP (`publish_release`, `delete_release`) saltaban la regla "no publicar releases sin pedido"; faltaba el slug; `.mcp.json` no estaba entre las rutas sensibles ni en el `when` del chequeo init.
**Proposal:** cuando se suma un servidor MCP con herramientas que publican o borran, implement-issue debería pedir una regla `permissions.ask`/`deny` para ese servidor: el hook de Bash no lo cubre.
