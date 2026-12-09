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

## Validación en Supabase principal

Con autorización expresa se aplicaron las dos migraciones, primero separación de modos y después programación de tipos. Antes se comprobó que no había anfitriones activos en los dos minutos anteriores y se guardaron las definiciones y ACL originales. Las 12 salas recuperables conservaron su estado y quedaron clasificadas. Se verificaron los tres triggers.

La prueba remota ejecutó dos partidas completas de Adivínalo con cuatro identidades de prueba, 30 preguntas en total. Verificó la recuperación del anfitrión y del jugador, el personaje y la respuesta registrada, el podio, la revancha sin repetir preguntas y el campeonato acumulado de dos partidas. También comprobó que un usuario ajeno no puede recuperar la partida. Se usaron roles de PostgreSQL y relojes adelantados únicamente en la sala de prueba. Toda la prueba se revirtió al terminar.

Adivínalo → Respóndelo se comprobó con las RPC de salida e inicio, conservando el QR y ocultando el quiz anterior. Respóndelo → Adivínalo se comprobó preparando el estado final de Respóndelo en esa misma sala temporal y llamando a la RPC real de inicio del quiz. El QR y el personaje se mantuvieron, y la vista de Respóndelo anterior quedó bloqueada. El cambio inverso desde el podio sigue pendiente en la interfaz. La RPC histórica `postgame_continue(uuid)` sigue ausente y queda fuera de las dos migraciones autorizadas.

La validación remota cubre RPC y permisos. Queda por probar la recarga desde navegadores conectados, incluidos Auth y Realtime en dispositivos reales. La Preview anterior sigue siendo la correcta porque solo cambió el servidor y la documentación.

## Reversión

El [respaldo](operations/adivinalo/before.sql) contiene las definiciones y ACL anteriores. La [reversión](operations/adivinalo/rollback.sql) restaura esas funciones y sus permisos, retira los tres triggers y deja inerte la columna de modo. Ejecutar el script completo en una transacción durante una ventana sin partidas activas. Después comprobar las RPC recuperadas y sus permisos. Registrar la reversión como una nueva operación y conservar el historial previo. La reversión se preparó y no se ejecutó en producción.

[Prueba ejecutada en Supabase](operations/adivinalo/remote-test.sql)
