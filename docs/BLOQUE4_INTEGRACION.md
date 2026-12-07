# Bloque 4 — integración segura en el motor existente

## Estado verificado
- Base: `feat/desarrollo-concurso` en `cabd832`.
- El motor original llega hasta `match_runs.phase = 'finished'`.
- `public.games.room_id` tiene una restricción UNIQUE. Por tanto **no se puede crear otra partida en la misma sala** sin adaptar antes el esquema y las lecturas.
- `public.start_game` y `public.get_game_view` obtienen la partida por `room_id`; también necesitan actualizarse antes de permitir varias partidas por sala.
- La clasificación usa `rank()` SQL (por ejemplo 1, 1, 3) y el desempate solo corresponde a empates con rango inicial <= 3.
- Los SQL locales no publicados de Codex `20261208070000_historial_de_partidas.sql` y `20261208080000_desenlace_concurso.sql` deben compararse antes de integrar una migración nueva de historial o estados. No se han leído ni reemplazado.

## Base creada en esta rama
- `game_private.match_podium_tie_groups(uuid)`: consulta interna de solo lectura, con privilegios de ejecución revocados a anon y authenticated, preparada como migración SQL independiente.
- `podiumRules.js`: comprobación UI de empates, sin autoridad sobre el ganador.
- `championshipRules.js`: proyección de acumulados de varios juegos, deduplicando por game_id; **solo orientada a visualización**, nunca a escribir puntos de manera autorizada.
- Pruebas unitarias de clasificación y empates.

## Pendiente antes de habilitar Revancha o Campeonato
1. Elegir e implementar el modelo de historial. Recomendación: historial de partidas en registros inmutables y puntero inequívoco a la partida activa de la sala; evitar borrar duelos para reiniciar.
2. Actualizar conjuntamente las lecturas `start_game`, `get_game_view`, `get_match_view`, `readHostRoom` y las operaciones de reanudación, siempre bajo bloqueo transaccional de la sala.
3. Diseñar y probar el flujo servidor de desempate: autores habilitados, votantes que no sean autores, pregunta inédita, votación anónima, empates repetidos y ausencia de electores. No añadir puntos de esta fase.
4. Implementar la votación de continuidad con una elección por participante y ronda; permitir segunda votación únicamente entre las opciones empatadas. Definir finalización segura si no hay electorado ni resultado.
5. Conservar reservas de personaje, accesorios, sesiones y QR. No volver a asignar personajes ocupados.
6. Acumulados del campeonato: una fila por pareja (campeonato, game_id, player_id), con unicidad SQL. Los puntos de una Revancha independiente no se suman por accidente.
7. Probar migraciones, permisos RLS, idempotencia, reconexión y los aforos 1/2/3/8/17/25 antes de cambiar producción.

## Política de despliegues
GitHub y cambios seguros de Supabase pueden avanzar por bloques. Desplegar Vercel solo cuando una integración funcional necesite pruebas reales en TV/móvil. Mantener `main` y la versión de producción intactas.

## Avances posteriores verificados en Supabase
- `20261208092000_archivado_automatico.sql`: trigger de cierre aplicado; archiva la puntuación dentro de la transición `match_runs.phase='finished'`, sin modificar el motor de duelos.
- `20261208093000_votacion_postpodio.sql`: tablas privadas de votación con una fila única por (partida, ronda de voto, jugador).
- `20261208094000_votacion_postpodio_rpc.sql`: RPC autorizadas de apertura, voto único instantáneo, cierre por tiempo/todos y segunda votación restringida a las opciones empatadas. El segundo empate queda `unresolved` hasta disponer de una regla acordada de recuperación.
- `20261208095000_campeonatos_series.sql`: series privadas de campeonatos y clasificación por sumas de partidas ya archivadas. No incluye partidas todavía en curso.
- En la rama existen `PostgamePanels.jsx`, estilos y la ampliación de `getGameView()` para mostrar esta votación tras el podio.

### Pruebas SQL ejecutadas
- Acceso anónimo rechazado por las RPC.
- Simulación transaccional con anfitrión y jugador: apertura de votación, voto aceptado, opción ganadora revelada y voto tardío rechazado.
- Primera votación empatada y segunda vuelta restringida a las opciones más votadas, con ganador correcto.
- Historial de partidas sin duplicación al rearchivar.
- Clasificación de campeonato con los mismos totales que los resultados archivados.
- Las pruebas transaccionales se terminaron con `ROLLBACK` y no dejaron votos o series ficticias en la base.
- No se ha ejecutado `npm run build` de la rama nueva ni una partida real de continuación. No confundir la prueba SQL con validación de TV/móviles.

### Pendiente crítico
- Las nuevas RPC no inician otra partida al finalizar la votación, y el botón de apertura es manual por ahora.
- El motor original conserva la restricción UNIQUE de `public.games.room_id` y el histórico de funciones `game_private.get_pilot_game_view_to_3c`, `public.start_game`, `public.match_submit`, `public.heartbeat_player` y RPC antiguas que presuponen una partida por sala. La migración de varias partidas debe adaptar **todas** las lecturas e inserciones de forma coordinada, con transacciones y tests, antes de quitar UNIQUE.
- Hay que implementar el desempate jugable del podio antes de abrir la votación familiar en partidas empatadas.
- Los SQL pendientes no publicados de Codex `20261208070000_...sql` y `20261208080000_...sql` todavía no se han recuperado; comprobar si se publican antes de integrar una migración global.
- Las migraciones ya aplicadas son aditivas y no están desplegadas como versión nueva de la app; la vista previa anterior no necesita cambiar para jugar su flujo normal.
