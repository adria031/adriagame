# Adria Game — Cambio de aforo: sin mínimo ni máximo fijo

Decisión del propietario, 7 diciembre 2026. **Prevalece** sobre los límites de 8–16 jugadores recogidos en documentos anteriores, hasta que se actualicen esos documentos. No implica aforo técnicamente infinito: el sistema deberá paginar o distribuir la carga y probar límites de rendimiento, pero **no rechazará una entrada simplemente por superar 16 jugadores**.

## Comportamiento deseado

- La sala de espera no muestra límite de plazas, barras «x/16», «sala llena» ni mensajes de «faltan 8».
- El anfitrión podrá empezar desde **un solo jugador inscrito y conectado**. Con **cero jugadores** no se inicia una partida: es un requisito lógico para disponer de alguien que pueda jugar, no un mínimo de aforo comercial.
- El máximo no se fija en producto. Cualquier cantidad de jugadores podrá incorporarse antes del comienzo mientras el backend soporte la capacidad y medidas ant abuso. Tras iniciar, la lista queda congelada y el QR solo permite recuperar a quien ya participa.
- Con 1 jugador, ofrecer duelos contra **«La casa»** sin votos humanos (o un modo individual expresamente diseñado); no prometer puntos derivados de votos inexistentes. Para la primera prueba funcional, al menos permitir inicio y recuperación con un jugador; la mecánica final individual se especificará al construir la ronda.
- Para 2 o más, los emparejamientos deben admitir grupos pequeños y grandes, números pares e impares; en impares, «La casa» sigue siendo opción y se deberá revisar la rotación cuando haya solo uno o dos participantes. Con 2 jugadores, ambos autores quedan excluidos del voto propio, de modo que no hay votantes elegibles: definir un modo alternativo de puntuación **sin inventar votos**.
- Con 3 jugadores, si un duelo enfrenta a dos, el tercero podrá votar. Para grandes grupos, no saturar la TV con todos los nombres o duelos simultáneos: mostrar páginas/grupos y como máximo tres duelos visibles en las tandas.
- El temporizador de 45 segundos, respuestas privadas, prohibición de voto propio, identidad anónima durante la votación, tres rondas y tres preguntas por jugador y ronda no cambian.
- Mantener aviso para adultos y catálogo de humor negro original.

## Lugares conocidos a cambiar

1. **React**: `src/features/lobby/session.js` exporta `MIN_PLAYERS=8` y `MAX_PLAYERS=16`; `Stage.jsx` usa esas cifras para habilitar el inicio, «faltan jugadores», «aforo completo» y tarjetas del plató. Revisar QR, indicador de usuarios y diseños con docenas/cientos de jugadores.
2. **Supabase lobby**: `get_joinable_room` devuelve `max_players=16`; `join_room` rechaza `v_count>=16`; `list_room_players` devuelve `counts.max=16`. Es imprescindible una migración nueva; un simple cambio de frontend sería engañoso.
3. **Supabase 3A**: `game_players.seat_number` limita la posición a 1–16 (`smallint`), y `start_game` exige 8–16; eliminar límites de producto en migración versionada (tipos de ID/índice suficientemente grandes). Mantener bloqueo de sala para concurrencia.
4. **3B**: el piloto `start_answer_demo` asigna la pregunta a los dos primeros puestos y por tanto requiere dos autores. Especificar y adaptar el piloto para un jugador sin comprometer seguridad ni inventar otro UID.
5. **Reparto futuro y rendimiento**: generar parejas con exactamente tres respuestas por jugador, tandas de máximo tres duelos visibles en TV, reglas de empates/votación para salas pequeñas. Para grupos grandes, valorar paginación, límites por consulta y control de carga; no imponer un aforo oculto arbitrario.
6. **Documentación**: actualizar `docs/DOCUMENTO_MAESTRO.md`, `docs/REGLAS_MOTOR_FASE3.md`, `docs/CONTRATO_FASE3A.md`, `docs/CONTRATO_FASE3B.md` en la rama de implementación o añadir referencias explícitas a esta decisión.

## Orden seguro

- Codex prepara rama y PR con **propuesta de migración SQL** para quitar topes reales de `join_room`, `start_game`, `seat_number` y contadores, y revisar un modo válido de 1 participante. No ejecutar SQL aún.
- ChatGPT revisa, aplica y prueba la migración con 1, 2, 7, 8, 16, 17 y 25 participantes y entradas simultáneas. Asegurar acceso privado y no borrar partidas existentes.
- Codex implementa React y prueba en varios tamaños y dispositivos. Solo publicar cuando frontend y backend sean compatibles.
