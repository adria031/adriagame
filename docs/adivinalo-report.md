# Adivínalo · revisión de integración

La rama partió de `aaf08aa`, que coincidía con el remoto al iniciar la revisión.

## Modos y recuperación

Las migraciones `20261209210200_adivinalo_active_mode.sql` y `20261209210300_adivinalo_schedule_types.sql` identifican el modo activo en la sala, protegen las vistas y la recuperación de partidas anteriores y garantizan los cuatro tipos de pregunta en cada partida. Se aplican en ese orden. Conservan registros, puntuaciones, personajes y códigos existentes. La selección da prioridad a preguntas que aún no han salido en la sala.

La prueba con cuatro identidades ejecuta las RPC en Postgres local durante las 15 preguntas, comprueba los plazos, los duplicados, la privacidad de la solución, el empate por cercanía, la recuperación, el podio y la revancha. Después inicia Respóndelo en la misma sala con el mismo jugador y personaje. La suite existente completa Respóndelo hasta el podio con 1, 2, 3, 8, 17 y 25 participantes.

## Televisión, móvil y audio

Se conservan los 41 PNG originales. La revelación agrupa los retratos por respuesta sin duplicarlos y muestra resultado, medalla y racha cuando corresponden. La clasificación respeta las posiciones compartidas. Se retiró la llamada de Respóndelo al sistema de locuciones. Ambos modos conservan su música y efectos.

Las [36 capturas](screens/adivinalo/) se realizaron con datos simulados en Chromium, en TV 1920×1080 y 1366×768 y móvil 390×844. La comprobación geométrica incluye ocho jugadores en la misma opción y ausencia de desplazamiento horizontal. Las capturas no verifican audio audible ni dispositivos físicos.

## Preview y pendientes

[Preview de la rama en Vercel](https://adriagame-party-git-feat-adivinalo-adria031s-projects.vercel.app/)

La revisión de solo lectura confirmó 240 preguntas y la RPC de recuperación del quiz en el proyecto principal. Las dos migraciones nuevas se probaron en Postgres local. Su aplicación al proyecto principal requiere autorización específica, ya que el cambio de modo ajusta RPC compartidas. Falta repetir el flujo en Supabase remoto tras aplicarlas. En el proyecto remoto tampoco se detectó la RPC histórica de continuación de Respóndelo, que queda fuera de estas dos migraciones.
