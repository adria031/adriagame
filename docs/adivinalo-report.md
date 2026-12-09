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

## Prueba de navegador contra la Preview

Playwright ejecutó dos partidas completas desde la interfaz, cada una con cinco contextos independientes de Chromium. Se descodificó el QR renderizado y se usó su enlace para abrir los cuatro móviles. Cada móvil eligió un personaje distinto. Las dos partidas recorrieron las 15 preguntas, los cuatro tipos y las tres rondas. Se comprobaron los plazos del servidor al abrir las preguntas y la revelación tras enviar las cuatro respuestas. La TV recibió eventos privados Realtime al incorporarse los jugadores. Las fases de Adivínalo se actualizaron mediante el sondeo de su RPC.

La primera ejecución reveló una carrera durante el arranque. Un móvil podía consultar la recuperación antes de que empezara Adivínalo y encontrar la sala cerrada en la siguiente llamada. La corrección reintenta la recuperación en ese intervalo. La Preview del commit `845f8b6` verificó la recarga simultánea de la TV y un móvil en la primera pregunta, la recarga de ese móvil tras enviar y la recarga de los cuatro en el podio. También se abrió el campeonato y arrancó una revancha.

En la segunda partida, «Cambiar de modo» devolvió al mismo QR, con los mismos cuatro móviles y personajes. Al iniciar Respóndelo, los cuatro recibieron la pantalla de escritura. Una lectura de Supabase confirmó que se conservaron los cuatro personajes en la nueva partida. No se prepararon fases mediante SQL.

El cambio inverso sigue bloqueado en la interfaz. El podio de Respóndelo carece de «Cambiar de modo», la sala sigue en juego al terminar el motor y el esquema remoto conserva la restricción de una partida de Respóndelo por sala. La validación anterior mediante RPC cubre únicamente la entrada desde un estado final preparado. Sigue pendiente diseñar y verificar la transición real desde el podio.

Compilación superada. La suite terminó con 60 pruebas aprobadas y una omitida. Esta ronda de validación usó navegadores emulados, con la excepción de certificado limitada a Chromium en el entorno de pruebas. Los identificadores de prueba se guardaron fuera del repositorio y la limpieza se limitó a las salas e identidades anónimas de las ejecuciones.

## Integración de los dos modos

El selector del anfitrión reutiliza el lobby y el QR. El catálogo declara los modos disponibles, el mínimo de jugadores y los que aún no se pueden lanzar. Respóndelo y Adivínalo comparten las acciones del podio. El anfitrión puede volver al selector mientras los móviles conservan su perfil y muestran la espera.

La migración `20261209210400_shared_game_session.sql` conserva el historial de Respóndelo con un índice que limita a una la partida activa por sala. La salida del podio comprueba la identidad del anfitrión y la partida finalizada bajo un bloqueo de sala. Al cerrar el juego activo, los datos de jugadores y accesorios permanecen en la sala. El campeonato de Respóndelo suma sus resultados archivados y el de Adivínalo suma sus quizzes terminados.

La migración se aplicó en Supabase principal con autorización expresa, tras pasar las pruebas locales y guardar las definiciones previas. Antes de plantear una reversión del esquema se debe comprobar si ya existen varias partidas archivadas por sala. Restaurar la restricción anterior directamente sería incompatible con ese historial.

En el primer recorrido de navegador, Respóndelo llegó al podio, abrió el campeonato y devolvió la TV al selector. Se detectó una carrera al recuperar el móvil durante el cambio de estado. La corrección revalida la fase y comparte la misma recuperación entre los envíos del juego y Realtime. La regresión automatizada reproduce el intervalo entre la lectura de la sala y la lectura de la partida.

La compilación y la suite final pasaron con 61 pruebas aprobadas y una omitida. La prueba local de Postgres comprueba el historial de ambos modos, el rechazo a anfitriones ajenos o partidas pendientes, la recuperación del accesorio y la separación de los puntos.

En la repetición contra la Preview de `2e51988`, Playwright usó una TV y cuatro móviles independientes. Completó las tres rondas y el desempate de Respóndelo, abrió su campeonato, volvió al selector y completó las 15 preguntas y el podio de Adivínalo. Después volvió al mismo selector y los cuatro móviles recibieron las preguntas de una segunda partida de Respóndelo. Ambos cambios se hicieron pulsando «Cambiar de juego» y mantuvieron el QR, los móviles y sus perfiles. En Supabase se verificaron cuatro perfiles idénticos entre las partidas, un Respóndelo archivado, uno activo y un quiz terminado. El segundo Respóndelo se verificó hasta su inicio.

[Preview validada](https://adriagame-party-48xu8az28-adria031s-projects.vercel.app/)
