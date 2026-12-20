# Glosario — <PROJECT>

> Palabras del dominio que no se cambian. Una por fila: término, definición, cómo se llama en el código y a qué contexto pertenece (ver [contextos](contexts.md)).

| Término | Definición | Nombre en el código | Contexto |
|---|---|---|---|
| TODO: término | TODO: qué significa en este dominio, en una frase | TODO: clase, tabla o función | TODO: contexto |
| encargado | El bot de Orca de un proyecto que propone qué issues lanzar y, con el "sí" de la persona, lanza workers de Orca que siguen `implement-issue` y `review-pr` en los worktrees del kit (ADR-009) | skill `encargado`, bot «Encargado <proyecto>» | — |
| coordinador | El bot de Orca de un proyecto por encima de los encargados de sus repos: responde sobre cualquiera, pasa el trabajo de código al encargado del repo con un handoff y no lanza nada él mismo (ADR-010) | skill `coordinador`, bot «Coordinador <proyecto>», `encargados.json` | — |
| chat de sala | El chat que un bot de Orca tiene para una sala de proyecto, separado de su Home Chat; Orca no tiene un reset para él, así que se rota sacando al bot de la sala y volviéndolo a sentar (#424, #426) | `bot-group-member-<id>`, skill `rotate-room-chat` | — |

TODO: completar. Un término que no está acá se propone en el PR que lo introduce.
