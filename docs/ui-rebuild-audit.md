# Auditoría de Respóndelo

Base auditada `a01d4a3` de `feat/bloque4-chatgpt`.

| Capa | Archivos y responsabilidad |
| --- | --- |
| Conexión | `src/lib/supabase/{client,lobby}.js`, `lobby/{session,gameSession,useRoomSync}.js`. Auth, sala, recuperación, heartbeat, snapshots, RPC y Realtime. |
| Partida | `match/matchSession.js` calcula tiempo restante con reloj de servidor, arbitra snapshots y encapsula comandos y envíos. El estado autoritativo y las reglas residen en las migraciones. |
| Controladores mixtos | `lobby/HostLobby.jsx`, `player/PlayerEntry.jsx` y `match/MatchPanels.jsx` contienen estado de sesión, temporizadores, controles y JSX. Se conserva el control y se sustituyen sus vistas por componentes de `src/ui`. |
| Desenlace | `match/{PodiumTiePanels,PostgamePanels}.jsx` mezclan intervalos, RPC y JSX. Las operaciones y sus tiempos se conservan. `ceremonyRules.js`, `podiumRules.js` y `championshipRules.js` contienen cálculos existentes. |
| Audio | `usePartyMusic.js`, `useShowEffects.js`, `showSoundPlan.js`, `stageDirection.js` y `narratorLines.js` orquestan señales existentes. |
| Presentación | `Stage`, `MinimalLobby`, `GameAudience`, `RoundBumper`, `Scoreboard`, `CeremonyStage`, `CharacterPortrait`, `CharacterPicker` y `PartyMedia` son vistas o utilidades de presentación. |

| Pantalla actual | Componente | Datos y origen |
| --- | --- | --- |
| TV · Entrada y lobby | HostLobby → Stage → MinimalLobby | Sala y jugadores de readHostRoom/useRoomSync, URL de playerUrl, llegadas locales, acción runMatch. |
| TV · Salida | StartingLights | Contador local controlado por HostLobby. |
| TV · Escritura | HostMatchPanel y GameAudience | match.progress y match.writing.activity de get_match_view; reloj matchRemaining. |
| TV · Pregunta, A, B, voto y veredicto | HostMatchPanel → Duel | match.phase y match.duels de get_match_view; únicamente campos autorizados por RPC. |
| TV · Clasificación y podio | Scoreboard, CeremonyStage, RoundBumper | match.ranking, previous_ranks, participants y championship de get_match_view. |
| TV · Desempate y continuación | HostPodiumTiePanel y HostPostgamePanel | view.podium y view.postgame, acciones de RPC existentes y refresco de HostLobby. |
| Móvil · Entrada y espera | PlayerEntry y CharacterPicker | readPlayerRoom, get_room_characters, perfil recuperado y reservas; elegir guarda vía choose_room_character. |
| Móvil · Escritura y espera de turno | PlayerMatchPanel → AnswerForm | get_match_view, match.my_question y matchRemaining; match_submit envía el borrador confirmado. |
| Móvil · Presentación, votación y resultado | PlayerMatchPanel → Duel/Ballot | match.duels, can_vote, my_vote y resultados filtrados por get_match_view. |
| Móvil · Resultado propio y final | Scoreboard, PlayerPostgamePanel, PlayerPodiumTiePanel | me, ranking, podium, postgame y championship de la misma vista. |
| Pilotos históricos | HostAnswerPanel, PlayerAnswer, VotingPanels | answer_demo y voting_demo de las vistas antiguas. Se preserva recuperación. |

## Estilos de partida

- `src/app/respondelo.css` es la hoja activa anterior. Cubre TV, entrada, mando, tarjetas, lobby, ranking y podio.
- `partyArt.css`, `gameController.css`, `gameRedesign.css`, `minimalLobby.css`, `characters.css`, `tv.css`, `show.css`, `gameAudience.css`, `arcade.css`, `arcadeController.css` y `app/styles.css` ya estaban borrados en la base.
- `arena.css` y `showVisualEffects.css` son imports de componentes históricos fuera del enrutamiento actual.
- `answers.css` y `voting.css` acompañan los pilotos recuperables. Desacoplarlos exige mantener sus JSX y contratos de recuperación.

## Identidad de personajes

| ID almacenado | Referencias |
| --- | --- |
| ulises | catálogo cliente, migración de reservas, perfiles y snapshots históricos |
| vera | catálogo cliente, migración de reservas, perfiles y snapshots históricos |
| wanda | catálogo cliente, migración de reservas, perfiles y snapshots históricos |
| ximena | catálogo cliente, migración de reservas, perfiles y snapshots históricos |
| yago | catálogo cliente, migración de reservas, perfiles y snapshots históricos |

`20261208050000_personajes_reservas.sql` establece los 25 IDs, un patrón que exige una letra inicial, claves foráneas desde players y game_players, y un índice único parcial por sala. La RPC comprueba que el ID esté habilitado. Los nombres `01_tosti` a `20_polo` son IDs de la UI y se traducen al identificador existente para el guardado. Cambiar los IDs de la base exigiría modificar el contrato, las claves foráneas y las reservas. La traducción de presentación evita esa migración.

La vista de juego muestra recuentos, autoría tras el cierre y voto propio autorizado. No publicaremos listas de votantes sin un contrato de servidor específico. Los tiempos visuales seguirán las etapas que confirma la vista y no dirigirán el reloj del juego.
