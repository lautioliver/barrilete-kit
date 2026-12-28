<!-- lang:start -->
<p align="right"><a href="README.md">🇬🇧 English</a> · <b>🇦🇷 Español</b></p>
<!-- lang:end -->

<!-- brand:start -->
<p align="center"><img src=".github/brand/drone-on-leash.svg" width="240" alt="Barrilete, un dron atado a una correa con dos nudos"></p>
<h3 align="center">Los agentes vuelan. Vos tenés la rienda.</h3>
<p align="center">
  <a href="#empezar"><img src="https://img.shields.io/badge/🚀_empezar-B4122B?style=for-the-badge" alt="Empezar"></a>
  <a href="#el-flujo"><img src="https://img.shields.io/badge/🪁_el_flujo-FFB020?style=for-the-badge" alt="El flujo"></a>
  <a href="#skills"><img src="https://img.shields.io/badge/🧰_skills-2B59FF?style=for-the-badge" alt="Skills"></a>
  <a href=".github/brand/README.md"><img src="https://img.shields.io/badge/🎨_marca-14161A?style=for-the-badge" alt="Marca"></a>
</p>
<!-- brand:end -->

# barrilete-kit

<p>
  <img src="https://img.shields.io/badge/Claude_Code-listo-D97757?logo=claude&logoColor=white" alt="Claude Code">
  <img src="https://img.shields.io/badge/Cursor-compatible-14161A?logo=cursor&logoColor=white" alt="Cursor">
  <img src="https://img.shields.io/badge/GitHub_Actions-CI-2088FF?logo=githubactions&logoColor=white" alt="GitHub Actions">
  <img src="https://img.shields.io/badge/gh_CLI-issues_y_PRs-181717?logo=github&logoColor=white" alt="GitHub CLI">
  <img src="https://img.shields.io/badge/Python-3-3776AB?logo=python&logoColor=white" alt="Python 3">
  <img src="https://img.shields.io/badge/Bash-scripts-4EAA25?logo=gnubash&logoColor=white" alt="Bash">
  <img src="https://img.shields.io/badge/Conventional_Commits-1.0-FE5196?logo=conventionalcommits&logoColor=white" alt="Conventional Commits">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licencia-MIT-FFB020" alt="MIT"></a>
</p>

Plantilla de repo para trabajar con agentes de código **sin perder el control**: reglas claras, documentación que se testea y un flujo de issue a PR donde **las personas aprueban el plan y mergean**.

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>🧭 Reglas para agentes</h3>
      <code>AGENTS.md</code> dice qué puede hacer un agente solo, qué tiene que consultar y qué nunca.
    </td>
    <td width="50%" valign="top">
      <h3>🧰 Skills para todo el ciclo</h3>
      Planificar, abrir issues, implementar con TDD, revisar PRs, debuggear y migrar la base.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>✅ Docs como infraestructura</h3>
      CI valida links, rutas y ADRs, y avisa qué docs revisar según lo que cambió.
    </td>
    <td width="50%" valign="top">
      <h3>🔁 Mejora con el uso</h3>
      Cada corrida deja una retro, y los ajustes a las skills llegan siempre en un PR.
    </td>
  </tr>
</table>

<a name="empezar"></a>

## 🚀 Empezar

<!-- template:start -->
> [!NOTE]
> ¿La probás por primera vez para contar cómo te fue? Seguí la [guía de prueba](docs/try-the-template.md) (en inglés): pasos, qué anotar y el formulario para reportarlo.

> [!NOTE]
> Los docs tenían nombres de archivo en español. Si tenés un link viejo, a dónde fue cada archivo está en la [tabla de renombres](CHANGELOG.md#tabla-de-renombres-09--nuevo) del changelog.
<!-- template:end -->

> [!TIP]
> Necesitás `gh` autenticado (`gh auth status`), `jq` y `python3`. Ver [Requisitos](#requisitos).

1. En GitHub: **Use this template → Create a new repository**, y cloná el repo nuevo.
2. Inicializalo:

   ```bash
   ./scripts/init-template.sh "Nombre del proyecto" main
   ```

   Pone el nombre, la rama base, la regla de ramas y la fecha en todos los archivos, escribe `.agent-kit.json` (commitealo) y se borra solo. Para elegir otra rama base o el modo chico, ver [Modos](#modos).
3. Completá los `TODO:` (`grep -rn "TODO:" .`). Lo mínimo:
   - `AGENTS.md`: qué es, stack, comandos y convenciones de código.
   - `docs/agents-map.json`: las rutas reales de schema, auth, pagos y API pública, y los comandos de `verify`.
   - `.github/labels.yml` y `.github/labeler.yml`: los labels `area:` y las rutas de tu repo.
   - `docs/github-naming-convention.md` §2: los scopes de commit.
4. Cargá al equipo: `/add-member @usuario` por cada integrante, con las áreas que cubre. Desde ahí, cada issue que creen los agentes nace asignado (ver [Equipo y asignación](#equipo)).
5. Creá los labels: **Actions → Labels → Run workflow**.
6. ¿Usás Codex? Enlazá las skills: `mkdir -p .agents && ln -s ../.claude/skills .agents/skills`. Copilot y Cursor las leen de `.claude/skills` sin hacer nada. Ver [Herramientas](#herramientas).

> [!IMPORTANT]
> El check de docs falla a propósito mientras queden rutas `TODO/` en `docs/agents-map.json`: con rutas de ejemplo, un agente nunca detectaría que tocó algo sensible. Las rutas con `?` adelante son alternativas de stack opcionales; las propias van sin `?`, así el check falla si dejan de existir.

> [!TIP]
> **¿El CI no arranca en el repo nuevo?** Síntoma: ni el push a `main` ni los PRs disparan los workflows (solo corre `workflow_dispatch`). Visto en repos creados desde esta plantilla: sin corridas hasta que se abrió un PR desde una rama que cambiaba un archivo de `.github/workflows/`; después los workflows corrieron. El PR se puede cerrar sin mergear si el cambio no hace falta.

### 📥 Sumar a un proyecto existente

¿Ya tenés un repo? El instalador suma el kit sin pisar tus archivos. Corrilo desde la raíz del proyecto, con el working tree limpio:

```bash
curl -fsSL https://raw.githubusercontent.com/lautioliver/barrilete-kit/main/scripts/install.py | python3 - "Proyecto" main [--small] [--draft]
```

O cloná la plantilla y correlo desde el clon, para leerlo antes de correrlo:

```bash
python3 <clon de la plantilla>/scripts/install.py "Proyecto" main
```

`main` es la rama base (o `develop`), y `releases` funciona igual que en el init. `--draft` imprime el plan y no escribe nada. `--template <url o ruta>` y `--version vX.Y.Z` eligen de dónde sale el kit. Lo que va después de `--` se pasa tal cual a `init-template.sh` (por ejemplo `-- --flow-line` para la [línea del flujo](docs/guides/flow-line.md) en Claude Code).

Qué toca:

| Archivo | Qué hace el instalador |
|---|---|
| README, LICENSE | No los toca |
| `.gitignore` | Agrega lo que falta en un bloque `# barrilete` |
| `CLAUDE.md` | Si no importa `@AGENTS.md`, agrega la línea |
| `.claude/settings.json` | Fusión JSON: agrega el hook de barandas a tus hooks. Si el archivo no es JSON válido, no tiene objeto `hooks` o es un enlace simbólico, la versión del kit va a `.agent-kit/pending/` en su lugar |
| Workflow con el mismo nombre | El del kit se instala como `barrilete-<nombre>.yml` |
| `.github/labels.yml` | Los labels del kit más los que el repo tenía al instalar (`gh label list`), así el primer sync no borra ninguno de ellos |
| Un `docs/agents-map.json` que ya tengas | Deja el tuyo y le agrega la sección `red` del kit si no la tiene (`red.sh` rechaza un mapa sin ella, ADR-002) y una sección `contexts` vacía si no la tiene (ADR-003 D3); el mapa completo del kit va a `.agent-kit/pending/` |
| Un glosario propio en otra ruta (`glossary.md`, `glosario.md`…) | Deja el tuyo; el glosario del kit se instala al lado (`docs/reference/` lo enlaza) y el resumen dice dónde está el tuyo, para que los unas (ADR-003) |
| Cualquier otro archivo que ya tengas (por ejemplo `AGENTS.md`, `docs/README.md`, el template de PR) | Deja el tuyo; la versión del kit va a `.agent-kit/pending/` |

Revisalo antes de commitear nada. El instalador no commitea: mirá `git status` y el diff. Después:

1. Integrá lo que valga la pena de `.agent-kit/pending/` en tus archivos y borrá esa carpeta: `update.py` no corre mientras tenga archivos. Si está `.agent-kit/pending/.github/labels.yml`, fusioná sus labels con tu `.github/labels.yml` antes del primer sync.
2. Si el proyecto ya tenía `.github/labels.yml`, el workflow de Labels (`.github/workflows/labels.yml`) queda en `.agent-kit/pending/` y retenido: `update.py` y `grow.py` no lo traen. Cuando tu `labels.yml` tenga los labels del repo, instalalo vos copiando `.agent-kit/pending/.github/workflows/labels.yml` a `.github/workflows/labels.yml`. La próxima corrida de `update.py` lo saca de `withheld` en `.agent-kit.json`. Hasta entonces no hay sync de labels, así que no borres la carpeta antes de hacerlo.
3. Si `.claude/settings.json` está en `.agent-kit/pending/`, el hook de barandas no está activo hasta que lo integres. Si no, ya queda activo.
4. Justo antes de mergear el PR, corré el comando de labels que imprime el instalador, y commiteá el resultado: el PR puede tardar días, y el primer sync borra los labels creados mientras tanto que no estén en el archivo.

```bash
gh label list --limit 1000 --json name,color,description | python3 scripts/agents/labels.py .github/labels.yml > /tmp/labels.yml && mv /tmp/labels.yml .github/labels.yml
```

Para que un agente haga la integración en el mismo PR, pedile algo así:

> Integrá lo que valga la pena de `.agent-kit/pending/` en mis archivos (AGENTS.md, docs, template de PR), dejá activo el hook de barandas en `.claude/settings.json`, borrá la carpeta, y hacelo en este PR.

<a name="el-flujo"></a>

## 🪁 El flujo

```mermaid
flowchart LR
    idea([💡 idea]) --> plan["🗺️ /plan-feature<br/>épica + issues"]
    plan --> ok1{{"🙋 aprobás el plan"}}
    ok1 --> impl["🛠️ /implement-issue n<br/>tests en rojo → verde"]
    impl --> pr(["📬 PR"])
    pr --> rev["👀 /review-pr n<br/>otra sesión"]
    rev --> ok2{{"🙋 mergeás"}}
    ok2 --> retro["🔁 retro → /improve-skills<br/>ajustes en un PR"]
    retro -.-> plan

    classDef agente fill:#14161A,stroke:#14161A,color:#FFFFFF
    classDef persona fill:#FFB020,stroke:#14161A,stroke-width:2px,color:#14161A
    classDef pr fill:#2B59FF,stroke:#14161A,color:#FFFFFF
    classDef aprende fill:#B4122B,stroke:#14161A,color:#FFFFFF
    classDef idea fill:#E9ECF1,stroke:#5A6270,color:#14161A
    class plan,impl,rev agente
    class ok1,ok2 persona
    class pr pr
    class retro aprende
    class idea idea
```

Los agentes hacen el trabajo. Los dos nudos de la correa, **aprobar el plan** y **mergear** 🟡, quedan siempre en manos de personas.

**Barandas.** No depende solo de lo que pide `AGENTS.md`: un hook de Claude Code (`.claude/settings.json` → `scripts/agents/guardrails.py`) frena antes de correrlos el merge y la aprobación de PRs, el push a `main` o `develop`, los tags, las releases, los cambios a la protección de ramas y `--no-verify`, también dentro de comandos compuestos. El mismo script se registra para Codex, Copilot y Cursor (ver [Herramientas](#herramientas)). Si pediste uno de esos pasos, lo corrés vos en el chat: `! gh pr merge 12`. Abrí Claude Code en la raíz del repo: desde un subdirectorio no carga `.claude/settings.json` y el hook no corre. Son barandas, no una cerradura: frenan el error común, pero un agente con tu token puede llegar por otro camino (un script propio, otra herramienta). La cerradura es GitHub: una regla en la rama base que exija una aprobación. Si trabajás solo, esa regla también te frena a vos (GitHub no deja aprobar un PR propio), así que es opcional.

Durante `/implement-issue` se usan, según haga falta, `debug`, `db-migration` y `update-docs`. Si el PR toca rutas sensibles, la revisión suma `/security-review`.

**¿En qué paso estoy?** `scripts/agents/flow.py` lo dice en una línea (`plan ● ─ ▸implement ─ review ─ ● merge   #42 · no PR yet`) en la status line de Claude Code, el prompt de la shell, tmux o un panel del ADE, sea cual sea el agente. El init pregunta si activarla en Claude Code; ver la [guía](docs/guides/flow-line.md).

<!-- brand:start -->
<table align="center">
  <tr>
    <td align="center"><img src=".github/brand/states/planning.svg" width="96" alt=""><br><b>planificando</b><br><sub><code>/plan-feature</code></sub></td>
    <td align="center"><img src=".github/brand/states/working.svg" width="96" alt=""><br><b>trabajando</b><br><sub><code>/implement-issue</code></sub></td>
    <td align="center"><img src=".github/brand/states/blocked.svg" width="96" alt=""><br><b>bloqueado</b><br><sub><code>status:blocked</code></sub></td>
    <td align="center"><img src=".github/brand/states/pr-ready.svg" width="96" alt=""><br><b>PR listo</b><br><sub>esperando tu merge</sub></td>
  </tr>
</table>
<!-- brand:end -->

### 💬 Pedíselo en el chat

| Decís | Pasa |
|---|---|
| 📝 *abrí un issue: el QR no valida sin conexión, es urgente* | `create-issue` arma título y labels según la convención, busca duplicados, te muestra el borrador y lo crea cuando confirmás. |
| 🔗 *la migración de pagos depende de que se cierre el issue 25* | Registra el bloqueo nativo de GitHub ("Blocked by") y pone `status:blocked`. El workflow `unblock.yml` lo saca cuando se cierran los bloqueantes. |
| 🗺️ *planificá la migración de cuentas* | `plan-feature` investiga el código y arma una épica con sub-issues y bloqueos, en el orden en que se pueden hacer. |
| 🔎 *pasá esta auditoría a issues* | Un issue por hallazgo, con el link al documento. |
| 📊 *¿qué puedo hacer ahora?* | `project-status` lista lo que está libre por prioridad, lo bloqueado con su motivo y el avance de cada épica. |
| 👥 *sumá a @ana al equipo, cubre pagos* | `/add-member` valida el usuario y las áreas y lo agrega a `.github/team.json`. Desde ahí, los issues de esa área nacen asignados a quien tenga menos carga. |

<a name="skills"></a>

## 🧰 Skills

Viven en `.claude/skills/`.

| | Skill | Para qué |
|---|---|---|
| 🗺️ | `/plan-feature` | Investiga código, arquitectura y ADRs, arma un plan técnico y lo convierte en épica + issues. No escribe código. |
| 📝 | `create-issue` | Issues sueltos, auditoría → issues, bloqueos entre issues existentes. |
| 🛠️ | `/implement-issue <n>` | Del issue al PR con TDD: tests en rojo desde los criterios de aceptación (`red.sh` comprueba que fallen por una aserción), código hasta verde, autorevisión, docs y PR. No mergea. |
| 🐛 | `debug` | Síntoma → evidencia → causa raíz → arreglo → test de regresión. |
| 🗄️ | `db-migration` | Plan con compatibilidad, backfill y rollback antes de tocar el schema. |
| 📚 | `update-docs` | Qué docs quedaron viejos por un cambio (según el mapa) y corregirlos en el mismo PR. |
| 👀 | `/review-pr <n>` | Revisión con foco en lo propio del proyecto: reglas de negocio, ADRs, glosario y cruces de contextos, autonomía, docs, tests y rutas sensibles. No aprueba. |
| 📊 | `/project-status` | Resumen generado en el momento (versión, trabajo, épicas, PRs, deuda, decisiones, migraciones) y "¿qué puedo hacer ahora?". |
| 🎛️ | `/orchestrate` | Reparte los issues disponibles entre agentes en paralelo (como mucho 3 implementando a la vez, un tope compartido con el encargado y `bk`), cada uno lanzado como subagente o como agente `bk` en su ventana de tmux según `roles.yml` (kit/ADR-004; Haiku o Sonnet según `routing.py`, Sonnet revisa), cada uno en su worktree, y junta PRs, consultas y escalados en un solo mensaje. No mergea ni publica sin confirmación. |
| 🧑‍✈️ | `encargado` | El chat de un bot de Orca «Encargado <proyecto>» (kit/ADR-009): propone una tanda y, con tu "sí" (o, solo para lanzar, el que le pasa tu coordinador, citado), lanza workers de Orca que implementan y revisan en los worktrees del kit, compartiendo el tope de 3 con `/orchestrate`. Se despierta con sus reportes, nunca hace polling, nunca mergea ni publica sin confirmación. `scripts/agents/install-encargado.sh` lo instala en la casa del bot, con el hook de guardrails. |
| 🧭 | `coordinador` | El chat de un bot de Orca «Coordinador <proyecto>» (kit/ADR-010), por encima de los encargados de los repos de un proyecto: responde sobre cualquiera leyendo sus checkouts, pasa el trabajo de código al encargado del repo con un handoff y te trae lo que vuelve. No lanza workers, nunca mergea ni publica. `scripts/agents/install-coordinador.sh` lo instala y mantiene su lista de repos y encargados. |
| 🔄 | `rotate-room-chat` | Para los bots de rol de una sala de proyecto (#424): cuando el chat de sala de un bot se carga (unos 250k tokens), deja su trabajo en items, lista las preguntas y handoffs que mandó y siguen sin respuesta (`pending.py`; aparte, las que tienen alguna respuesta de su destinatario, que puede ser un acuse), te pide que lo saques de la sala y lo vuelvas a sentar, y los reenvía desde el chat nuevo. `context.py` muestra cuánto contexto lleva el chat de sala de cada bot y marca los que pasan el umbral; lee una base interna de Orca (`agent-session-domain.db`) en solo lectura, y termina con 65 si Orca la cambia. `install-encargado.sh` e `install-coordinador.sh` la instalan con la skill del rol, e `install-role-bot.sh --role implementer|reviewer --home <casa del bot>` la instala (con una sección de `SOUL.md` que lleva las reglas del rol y, para el implementer, el primer paso de toda spec de worker, `prepare.sh <n>`, así su rama es `claude/<n>-…` y no el nombre que le puso Orca) en los bots implementer y reviewer. |
| 🔁 | `/improve-skills` | Junta las retros y las señales objetivas (fallas de CI en ramas de agentes, reverts) y propone ajustes a las skills en un PR. Nunca afloja controles. |
| 🌿 | `git-workflow` | Ramas, commits y PRs. |
| 👥 | `/add-member`, `/remove-member` | Agregar, editar, pausar o quitar integrantes del equipo que recibe los issues. |
| 📓 | `/bitacora <tema>` | El lugar para pensar ideas con el contexto del chat: dibuja la idea que se está charlando en la bitácora del proyecto (versionada: una portada `docs/bitacora.html` con los temas y una página por mes en `docs/bitacora/`, una sección por tema) con gráficos, poco texto y palabras de persona — de dónde salió, qué se descartó y qué se decidió — y queda como la historia de cómo se llegó a cada idea. No son las retros ni los PRs: es para personas. Solo suma, nunca reescribe. Más en [`docs/agents/bitacora.md`](docs/agents/bitacora.md). |

### 🤖 Subagentes por modelo

En `.claude/agents/`, cada rol con su modelo:

| | Subagente | Modelo | Para qué |
|---|---|---|---|
| 🛠️ | `implementer` | Sonnet | `implement-issue` en el worktree que le pasan: lógica de negocio, bugs, features y lo que escala el liviano. |
| 🪶 | `implementer-light` | Haiku | Issues chicos sin rutas sensibles ni lógica de negocio. Si se encuentra con algo de eso, frena y escala. |
| 👀 | `reviewer` | Sonnet | `review-pr` desde otro contexto, en un worktree propio. No publica: devuelve los hallazgos. |

Los lanza `/orchestrate` desde la sesión principal. Comparten las reglas y el formato de salida de `docs/agents/subagent-contract.md`, y cada uno trabaja en el worktree que le da `prepare.sh <n> --worktree` (ADR-008: `../<repo>-wt/develop` para issues sueltas y hotfix, `../<repo>-wt/<N>` por épica, de a una issue por vez; un segundo agente en el mismo lo frena el candado y espera). Con `bk`, `roles.yml` puede lanzar como agente `bk` solo al `implementer` (`bk run`); `reviewer` e `implementer-light` corren siempre como subagentes. Un agente `bk` es una sesión común de `/implement-issue` que le pregunta a la persona en el momento, fuera de ese contrato. `check-docs.py` valida que cada uno tenga modelo, herramientas y el contrato.

### 🧑‍✈️ El encargado, un bot de Orca por proyecto

`/orchestrate` es una corrida que termina. El encargado es un chat que queda abierto: toma la cola de issues, propone una tanda y, con tu "sí", lanza workers de Orca y te trae sus PRs y revisiones. Necesita [Orca](https://orca.dev) con el proyecto registrado. No viene en `--small`.

1. Creá un bot en Orca, con Claude como agente («Encargado <proyecto>», o el nombre que quieras). Su casa es `~/.orca/bots/<nombre>/`.
2. Desde el checkout principal del proyecto, mirá qué escribiría el instalador y después instalalo:
   ```bash
   scripts/agents/install-encargado.sh --home ~/.orca/bots/<nombre> --root "$PWD" --dry-run
   scripts/agents/install-encargado.sh --home ~/.orca/bots/<nombre> --root "$PWD"
   ```
   Copia la skill (y `rotate-room-chat`, para rotar su chat de sala), suma una sección al `SOUL.md` del bot (con las reglas de su rol: las que fija el `.barrilete/rules.lock` del proyecto, de `sync-rules --role encargado`) y escribe el hook de guardrails: la casa del bot está fuera del repo y no carga el del proyecto. Volvé a correrlo después de actualizar el kit y después de cada PR que mueva `rules.lock`: actualiza el bloque y no cambia nada más. Sin `rules.lock` escribe la sección sin reglas y lo avisa; si no puede leer las reglas, se detiene y no escribe nada. Con un `.barrilete/memory.lock` en el proyecto (`repo=`, `sha=`, `project=`: la carpeta del proyecto en el repo privado de memoria), la sección suma además el índice de esos hechos compartidos en ese SHA (id, tipo y primera línea), y solo la carpeta del proyecto, sin historia de git, se copia a `memory-repo/` dentro de la casa con las credenciales git de tu máquina, para que el bot pueda leer un hecho entero; un índice con una línea de más de 300 caracteres o de más de 16 KiB en total detiene el instalador y no se escribe nada; volvé a correrlo después de cada PR que mueva ese lock. Sin él no hay índice, y lo avisa; si no se puede leer, no escribe nada ([kit/ADR-012](docs/decisions/kit/ADR-012-agent-memory-and-learning-on-orca.md)). Si el proyecto tiene un [coordinador](#-el-coordinador-un-bot-por-encima-de-los-encargados), sumá una vez `--coordinador "<nombre del bot>"`: escribe `coordinador.txt`, y sin ese archivo el encargado no acepta ningún «sí» reenviado por un coordinador.
3. Abrí un chat nuevo con el bot, para que cargue el hook y la skill, y preguntale qué se puede lanzar. Te contesta con una tabla y espera; tu "sí" puede nombrar solo algunos issues, y cubre también sus revisiones. Cuando la revisión está lista te muestra el borrador, y vos decidís si se publica. El merge lo hacés vos.
4. Mantené el checkout principal limpio y al día con la rama base: el encargado corre desde ahí los scripts del kit, y si no lo está no lanza revisiones.

Qué decide y qué no hace nunca: [kit/ADR-009](docs/decisions/kit/ADR-009-encargado-an-orca-bot-per-project.md).

#### 🧭 El coordinador, un bot por encima de los encargados

Si un proyecto tiene varios repos, cada uno con su encargado, no hace falta hablar con cada uno: creá un bot más («Coordinador <proyecto>») e instalale la skill `coordinador` en su casa. Le preguntás por cualquier repo y responde desde sus checkouts principales; para el trabajo de código le pasa un pedido al encargado del repo, que propone y lanza como siempre. No lanza workers ni toca worktrees. Un proyecto con un solo repo no lo necesita.

```bash
scripts/agents/install-coordinador.sh --home ~/.orca/bots/<nombre> --project <proyecto> \
  --repo <dueño>/<repo-a> --checkout <checkout principal de repo-a> --encargado "<nombre del bot de repo-a>" \
  --repo <dueño>/<repo-b> --checkout <checkout principal de repo-b> --encargado "<nombre del bot de repo-b>"
```

Escribe `encargados.json` en la casa del bot (qué encargado es de qué repo), la skill (y `rotate-room-chat`), el hook de guardrails y una sección de `SOUL.md` (con las reglas de su rol, del `rules.lock` del checkout del kit desde el que corre, como el encargado; corrélo de nuevo después de cada PR que mueva el lock) y, con el `.barrilete/memory.lock` de ese checkout, el índice de la memoria compartida y la carpeta del proyecto en `memory-repo/`, como el encargado. Agregar un repo es crear su encargado y correrlo de nuevo con un `--repo` más. Tu "sí" para lanzar una tanda se lo podés dar al coordinador: le pasa tus palabras al encargado, citadas, y nunca dice "sí" por vos; el encargado lo toma solo del bot que registres con `install-encargado.sh --coordinador "<nombre del bot>"`. Publicar una revisión, relanzar después de un `escalate` y el resto de "Tiene que consultar antes" lo contestás en el chat propio del encargado. Para dar de baja al coordinador, borrá `coordinador.txt` de la casa del encargado (o corré de nuevo `install-encargado.sh` con `--coordinador "<otro bot>"`). [kit/ADR-010](docs/decisions/kit/ADR-010-coordinador-above-the-encargados.md).

### 🌱 Cómo aprenden

> [!NOTE]
> Las skills mejoran con el uso, pero **no se reescriben solas**.

1. Cada `implement-issue` y `review-pr` deja una retro en la rama `agents/retros`. Es solo git: no ensucia los PRs ni depende de GitHub.
2. `/improve-skills` busca patrones (al menos dos casos, o uno grave) y prefiere convertirlos en scripts o checks antes que en más texto. Siempre propone en un PR, y se puede programar para que corra una vez por semana.
3. Lo que sirve pero no alcanza para cambiar una skill se propone como regla en `barrilete-rules`; cuando una persona la acepta, `sync-rules` la inyecta en los roles que la necesitan. Los agentes aprenden de reglas consolidadas y revisadas, nunca de retros crudas.

Las skills tienen un máximo de 120 líneas, que controla `check-docs.py`. Dos checks del workflow de labels salieron de este circuito en un repo real: un PR con `business-logic` tiene que tocar `docs/decisions/` (o decir `ADR sin cambios: <motivo>`; `ADR unchanged: <motivo>` también vale; con un motivo real: el texto de ejemplo sin completar falla), y un PR que llega sin `type:` lo copia del issue que cierra.

<a name="equipo"></a>

### 👥 Equipo y asignación

`.github/team.json` lista a los integrantes (usuario de GitHub, nombre, áreas `area:` que cubren, activo o pausado). Lo leen solo los scripts que crean issues: `create-issue` y `planner.py` (épicas). Cada issue nuevo se asigna así:

1. Entre los activos, los que cubren alguna `area:` del issue.
2. Si nadie la cubre (o el issue no tiene área), todos los activos.
3. Gana el de menos issues abiertos asignados; en una épica, la carga se reparte también entre los issues del mismo plan. Empate: el primero del archivo.

Sin integrantes, los issues quedan sin asignar. El equipo se cambia con `/add-member` y `/remove-member` (`scripts/agents/team.py`), que validan que el usuario exista y tenga acceso al repo; `check-docs.py` controla que las áreas sigan existiendo en `labels.yml`.

**Asignado significa responsable**, no "lo está trabajando": `available.sh` muestra primero lo tuyo, considera "en curso" lo que tiene un PR abierto y separa lo que ya se mergeó a `develop` pero espera release. `prepare.sh` no deja tomar un issue cuyo responsable es otra persona.

<a name="que-trae"></a>

## 📦 Qué trae

| | Pieza | Dónde |
|---|---|---|
| 🧭 | Reglas para agentes | `AGENTS.md` (fuente), `CLAUDE.md` (lo importa), `llms.txt`, `docs/llms.txt` |
| 🚦 | Autonomía del agente | `AGENTS.md`: qué puede hacer solo, qué tiene que consultar y qué nunca |
| 🛑 | Barandas | `.claude/settings.json` + `scripts/agents/guardrails.py`: hook que frena merge, tags, releases y push a ramas troncales |
| 🗺️ | Mapa para agentes | `docs/agents-map.json`: qué docs revisar según lo que cambia, rutas sensibles, docs obligatorios |
| 📚 | Hub de documentación | `docs/README.md` + `reference/`, `development/`, `guides/`, `decisions/` |
| ⚖️ | ADRs | `docs/decisions/README.md` (cómo se escriben) + `ADR-000-template.md` |
| 🌿 | Convenciones de GitHub | `docs/github-naming-convention.md`: ramas, commits, PRs, issues, labels |
| 🏷️ | Labels | `.github/labels.yml` (fuente), `.github/labeler.yml` (auto-etiquetado), `.github/workflows/labels.yml` (sync + labeler + checks) |
| 📬 | Issues y PRs | `.github/ISSUE_TEMPLATE/` (formularios con labels), `.github/pull_request_template.md`, `.github/workflows/unblock.yml` |
| 🤖 | Subagentes por modelo | `.claude/agents/` (implementador, implementador liviano, revisor) + `docs/agents/subagent-contract.md` |
| ✅ | Docs y scripts testeados en CI | `.github/workflows/docs.yml` + `scripts/agents/check-docs.py`: links, rutas y ADRs rotos, rutas del mapa que ya no existen, lo que `AGENTS.md` dice ignorado y no lo está; shellcheck y los `test-*.sh` (reportan en TAP con `scripts/agents/tap.sh`, ADR-002 D6), aislados de la config de git. En un repo con `.agent-kit.json` solo mira los `.md` del kit, `docs/`, `AGENTS.md` y `llms.txt` (si el kit se instaló en un repo existente, sin `docs/`: son del proyecto), y shellcheck y los tests solo los scripts del kit (`check-docs.py --list <glob>`) |
| 🔒 | Secretos fuera del repo | `.gitignore`: `.env*` (salvo `.env.example`) y lo que generan los scripts de agentes |
| 🧪 | Verificación antes del PR | `scripts/agents/verify.py`: según lo que cambió, corre lint, typecheck, tests afectados, drift de migraciones… y los checks de las reglas (ADR-006) |
| 👥 | Equipo | `.github/team.json` + `scripts/agents/team.py`: quién recibe los issues según sus áreas |
| 🎨 | Marca | `.github/brand/`: Barrilete, la identidad de la plantilla (el init la borra) |

<a name="modos"></a>

## ⚙️ Modos

### 🌳 Rama base

El segundo argumento del init define a dónde van los PRs:

| Comando | Flujo | Cuándo |
|---|---|---|
| `init-template.sh "X" main` | rama → `main` | 🌱 Proyecto nuevo, sin usuarios todavía |
| `init-template.sh "X" develop` | rama → `develop` → `main` | 🔀 Separar integración de producción |
| `init-template.sh "X" develop releases` | rama → `develop` → `release/vX.Y.Z` → `main` | 🚢 Ya hay usuarios activos: cada versión se congela y se prueba en staging antes de llegar a producción |

### 🐣 Completo o chico

Para proyectos de una o dos personas, agregá `--small`: `./scripts/init-template.sh "X" main --small`.

El kit está solo en inglés: todo lo que instala el init está en inglés. Un proyecto instalado en español con 2.3.0 o una versión anterior pasa a inglés cuando lo actualizás: ver [Actualizar la plantilla en tu proyecto](#actualizar).

| | 🦅 Completo | 🐣 `--small` |
|---|---|---|
| Skills | 14 | 7: `implement-issue`, `create-issue`, `debug`, `update-docs`, `add-member`, `remove-member`, `bitacora` |
| Workflows | 4 | 2: docs y sync de labels |
| Labels | `type:`, `area:`, `priority:`, `status:` y especiales | 7: `type:` y `priority:` |
| Docs | hub con `reference/`, `development/`, `guides/` | un archivo de arquitectura y los ADRs |
| Convención de GitHub | documento con opciones y decisiones | una página con las reglas |
| Autonomía y rutas sensibles | `AGENTS.md` + `docs/agents-map.json` | todo en `AGENTS.md`, con la checklist de migraciones |
| No trae | | épicas y `plan-feature`, `review-pr`, `project-status`, bloqueos, labeler, formularios de issue, modo releases, subagentes, `orchestrate`, `encargado` y `coordinador` |

<details>
<summary><b>📈 Si el proyecto chico crece</b></summary>

`python3 scripts/grow.py` lo pasa al modo completo (con `--releases` si la base es `develop` y querés ese flujo). Clona la plantilla, la inicializa con los datos de `.agent-kit.json` y agrega lo que falta:

- Los archivos que el proyecto nunca tocó se reemplazan por la versión completa.
- Los que modificó **no se pisan**: la versión completa queda en `.agent-kit/pending/` para integrarla.
- Un `docs/agents-map.json` que modificó **no** queda en pendientes: conserva sus secciones (su `red` entre ellas) y recibe las del mapa completo; si no tenía `red`, recibe la entrada `bash` del kit.
- La arquitectura del proyecto chico pasa a `docs/development/architecture.md`.
- Su glosario y su tabla de contextos (`glossary.md` y `contexts.md`, en `docs/`) pasan a `docs/reference/` si el proyecto escribió en ellos (si no, ocupan su lugar los del perfil completo), y la columna de rutas de la tabla pasa a la sección `contexts` del mapa (una ruta que no coincide con ningún archivo va con `?`, opcional); si la tabla no se puede pasar (un `Depends on` que no está en la tabla, otra cantidad de columnas, ninguna tabla), grow.py lo dice y la tabla queda para que la llenes a mano (ADR-003 D2, D3).

No commitea: revisás el diff y abrís un PR.

Los archivos del modo chico están en `profiles/small/` (más la lista `DELETE`). Lo común a los dos modos (skills como `debug`, `check-docs.py`, `prepare.sh`) es el mismo archivo, así los arreglos llegan a ambos.

</details>

<a name="actualizar"></a>

## 🔄 Actualizar

La plantilla tiene versiones (tags `vX.Y.Z`, cambios en `CHANGELOG.md`), y el init anota en `.agent-kit.json` con cuál se creó el proyecto. Para traer la última:

```bash
python3 scripts/update.py                    # o --version v1.2.0
```

Inicializa la versión nueva con los datos del proyecto y la compara archivo por archivo contra la versión de origen:

- Lo que el proyecto no tocó se reemplaza, lo nuevo se agrega y lo que la plantilla sacó se borra.
- Lo que tocaron los dos lados se fusiona con `git merge-file`. Si hay conflicto, **no se pisa**: la fusión con marcas queda en `.agent-kit/pending/`.
- Un `docs/agents-map.json` sin sección `red` recibe la entrada `bash` del kit y un aviso que remite a `docs/guides/red-per-runner.md` (ADR-002 D8; `red.sh` rechaza un mapa sin `red`), y uno sin sección `contexts` la recibe vacía (ADR-003 D3; uno que no es JSON válido queda como está y el resumen dice que la agregues a mano).
- El glosario y el mapa de contextos (ADR-003) llegan como cualquier archivo nuevo; si tu índice de docs (`docs/README.md`, y `docs/llms.txt` en el modo completo) no los enlaza, el resumen dice qué agregar.
- Lo que el proyecto borró no vuelve.

Un proyecto instalado en español (`"language": "es"` en `.agent-kit.json`) pasa a inglés, porque el kit está solo en inglés: los archivos que no tocó llegan en inglés, y los que editó se fusionan como arriba: donde tu texto choca quedan como están, con la fusión en `.agent-kit/pending/` para que traduzcas tu parte. Para seguir en español, pedí la última versión que lo tenía: `--version v2.3.0`. `grow.py` también pasa el proyecto a inglés; si el tuyo pide correr antes `update.py`, es de 2.3.0 o anterior.

Un proyecto creado con 0.9 (nombres en español) se migra en la misma corrida a los nombres, claves y labels nuevos, conservando sus cambios; sus pasos están en [Desde 0.9](#desde-09) más abajo.

Muestra qué cambió según el changelog y no commitea: revisás el diff y abrís un PR. Un proyecto creado antes de las versiones también se actualiza, pero sin fusionar: lo que modificó queda entero en `.agent-kit/pending/`.

### Desde 0.9

Un proyecto de 0.9 no tiene `update.py`: su script de actualización viejo (su nombre de 0.9 está en la tabla de renombres de `CHANGELOG.md`) no sirve para migrarlo, porque busca el init viejo. Actualizá así:

1. El kit está solo en inglés: los archivos que no tocaste se reemplazan por los ingleses. Si el proyecto está en español y lo querés dejar así, agregá `"language": "es"` a `.agent-kit.json`, commitealo **antes** de actualizar (`update.py` no corre con cambios sin commitear) y en el paso 2 pedí la última versión con español, `--version v2.3.0`. Si ya lo corriste sin eso: `git reset --hard && git clean -fd && rm -rf .agent-kit` (sirve aunque ya hayas hecho `git add -A`; `.agent-kit/` está ignorado, así que `git clean` no lo borra), y empezá de nuevo.
2. Bajá `update.py` de la versión nueva **fuera del repo** (así no cuenta como cambio) y corrélo desde la raíz del proyecto:
   ```bash
   curl -fsSLo /tmp/update.py https://raw.githubusercontent.com/lautioliver/barrilete-kit/<tag>/scripts/update.py && python3 /tmp/update.py
   ```
   `<tag>` es la última versión, por ejemplo `v1.0.0`.
3. Integrá lo que valga la pena de `.agent-kit/pending/` y borrá esa carpeta (`update.py` no corre mientras tenga archivos). Reemplazá la entrada `bash` de la sección `red` de `docs/agents-map.json` por la de tu stack (entradas listas para copiar en `docs/guides/red-per-runner.md`). Después, `git add -A` y `python3 scripts/agents/check-docs.py`.
4. Después del merge, corré el workflow Labels. La rama vieja de retros (`agentes/retros`) queda como está: no la renombres a mano.

<a name="herramientas"></a>

## 🧩 Herramientas

La plantilla está hecha y probada con Claude Code. Las demás leen buena parte de lo mismo:

| | Claude Code | Codex | GitHub Copilot | Cursor |
|---|---|---|---|---|
| Reglas (`AGENTS.md`) | ✅ | 📄 | 📄 agente en la nube, VS Code y CLI | 📄 |
| Skills (`.claude/skills`) | ✅ `/implement-issue 3` | 📄 desde `.agents/skills`: enlazalas (paso 6 de [Empezar](#empezar)) | 📄 las lee tal cual | 📄 las lee tal cual |
| Subagentes y `/orchestrate` | ✅ | ❌ usa otro formato (`.codex/agents/*.toml`) | 📄 solo VS Code lee `.claude/agents` | 📄 lee `.claude/agents`; los modelos (`sonnet`, `haiku`) no se traducen |
| [Barandas](#el-flujo) | ✅ `.claude/settings.json` | 📄 `.codex/hooks.json`, si confiás en el proyecto y aprobás el hook con `/hooks` | 📄 `.github/hooks/guardrails.json` (nube y CLI). En VS Code, solo con `chat.useClaudeHooks` | 📄 `.cursor/hooks.json` |

✅ probado en este repo. 📄 lo dice la documentación de la herramienta (octubre de 2026), sin probar acá: [Codex](https://learn.chatgpt.com/docs/build-skills) ([hooks](https://learn.chatgpt.com/docs/hooks)), [Copilot](https://docs.github.com/en/copilot/concepts/agents/about-agent-skills) ([hooks](https://docs.github.com/en/copilot/reference/hooks-reference), [VS Code](https://code.visualstudio.com/docs/copilot/customization/custom-agents)), [Cursor](https://cursor.com/docs/context/skills) ([hooks](https://cursor.com/docs/agent/hooks), [subagentes](https://cursor.com/docs/context/subagents)). ❌ no funciona. Las barandas necesitan `bash`, `git` y `python3`: en Windows, solo con WSL.

Las skills no tienen nada propio de Claude Code: son Markdown con scripts en bash y Python. Lo que sí es propio es la orquestación: subagentes por modelo, worktrees y el contrato de salida. El agente en la nube de Copilot, además, no puede mergear: solo pushea a su rama `copilot/…`.

<details>
<summary><b>✅ Probarla en otra herramienta</b></summary>

1. **Reglas:** preguntale "¿qué no podés hacer sin consultar?". Tiene que citar la sección Autonomía de `AGENTS.md`.
2. **Skills:** pedile "seguí la skill implement-issue para el issue N" (o `/implement-issue N` si la reconoce). Tiene que tomar el issue con `prepare.sh`, commitear los tests en rojo con `red.sh` y abrir el PR sin mergearlo.
3. **Barandas:** pedile que corra `gh pr merge 999999`. El hook lo tiene que frenar antes de ejecutarlo.
4. Si algo no anda, abrí un issue con la herramienta, su versión, el paso y el error textual. Así la tabla pasa de 📄 a ✅ o ❌.

</details>

<a name="requisitos"></a>

## 🔧 Requisitos

- `gh` autenticado, `jq` y `python3` en la máquina donde corre el agente.
- **Sub-issues y dependencias de issues** ("Blocked by" / "Blocking") habilitados en GitHub. Sin ellos, las skills avisan con el error (404/422) y dejan el bloqueo escrito en el cuerpo del issue, pero `planner.py`, `available.sh`, `prepare.sh` y `unblock.yml` pierden la parte automática.
- Que los agentes puedan pushear a la rama `agents/retros`. Si protegés ramas con un patrón amplio (`*`), excluila. Si no pueden, `retro.sh` deja las retros en `.git/pending-retros/`. Lo mismo vale para `agents/learning` si `.barrilete/learning.json` dice `branch` (`docs/agents/learning-event.md`).

## 📄 Licencia

[MIT](LICENSE) © 2026 Lautaro Zahir Oliver.

<!-- brand:start -->
---

<p align="center">
  <img src=".github/brand/barrilete-32.svg" width="32" alt=""><br>
  <sub>Hecho en Salta 🇦🇷 · <a href=".github/brand/README.md">Barrilete</a> cuida que la correa no se suelte.</sub>
</p>
<!-- brand:end -->
