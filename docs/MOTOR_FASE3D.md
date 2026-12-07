# Motor de partidas 3D

Este documento describe el contrato de servidor 3D y su integración con las pantallas de TV y móvil. El piloto 3C sigue disponible. El motor completo y el piloto son modos excluyentes de una partida.

## Flujo y API

1. Recuperar la sala y congelar los participantes con el flujo existente y `start_game`.
2. El anfitrión llama a `match_command(p_game_id, 'start', p_version)` antes de abrir el piloto. La operación asigna todas las preguntas y abre la primera ventana. Si el catálogo publicado es insuficiente, devuelve `NO_QUESTIONS_AVAILABLE` y la partida queda en `starting`.
3. TV y jugadores consultan `get_match_view(p_code)`. Conserva identidad, lista congelada, versión y reloj de servidor. Añade `match.phase`, `step`, `paused`, `remaining_ms` y el contenido autorizado de la fase. El QR mantiene la misma ruta.
4. Los móviles usan `match_submit(p_duel_id, p_kind, p_value)` con `answer` o `vote`. El servidor acepta una sola entrega de cada tipo por jugador y duelo. Repetir el envío idéntico recupera la confirmación. Un cambio se rechaza.
5. Tras vencer el plazo, la TV pide `match_command(..., 'advance', version)`. Se cierran las respuestas y se pasa a la siguiente ventana o a una tanda de voto. La tanda presenta hasta tres duelos. Si ningún duelo de la tanda necesita votos, pasa directamente a la revelación. Tras revelar la última tanda, se muestra la clasificación del acumulado. Después de la tercera ronda, la fase final conserva esa clasificación.
6. El anfitrión puede enviar `pause` y `resume` durante una fase con plazo. Se conserva el tiempo restante y no se admiten entradas nuevas durante la pausa. Repetir un comando con versión anterior devuelve `applied: false`. Ante recarga o fallo de red, releer el estado antes de enviar otro comando.

La futura interfaz debe solicitar el avance cuando expire el reloj y continuar las pantallas sin plazo mediante un control del anfitrión. La base de datos toma todas las decisiones de elegibilidad, plazo y puntuación. El motor no requiere cron ni servicios adicionales.

## Reparto

- Grupos pares: tres emparejamientos por jugador en tres ventanas.
- Grupos impares de al menos tres: dos jugadores descansan una vez, en ventanas distintas. Ambos se enfrentan en la cuarta ventana. En la tercera ventana, el descanso restante responde contra La casa. Se rota ese rival entre las tres rondas.
- Un jugador: tres duelos contra La casa por ronda. Dos jugadores: tres duelos entre ellos por ronda. Nunca se inventan votantes.
- Se reservan primero las preguntas con respuesta de La casa, y cada pregunta solo aparece una vez en la partida. El catálogo cubre 125 preguntas en total y 10 preparadas para La casa. Un grupo de 25 necesita 114. No hay un máximo fijo de producto, pero los grupos que requieran más preguntas que las publicadas necesitan ampliar el catálogo antes de iniciar.

## Privacidad y puntuación

La respuesta se muestra al autor asignado. Durante el voto, las opciones se barajan en servidor y la vista de la tanda omite autores y recuentos por opción. La revelación muestra autoría, recuento agregado y puntos. Cada usuario puede recuperar su propio voto. El aviso Realtime solo identifica la sala.

El registro de cada duelo conserva sus puntos definitivos. La clasificación suma los duelos revelados, con multiplicador dos en la tercera ronda y rango de competición para los empates. La casa no tiene cuenta ni posición. Las operaciones de escritura bloquean primero la sala y luego la partida, el mismo orden que usa la pila previa.

## Integración y verificación

Revisar primero los cambios de aforo libre de las PR #8 y #9, después la votación piloto de la PR #10. Aplicar las migraciones versionadas de 3D en orden: catálogo, motor. La interfaz de la fase 3E ofrece el motor completo en el plató.

`node --test tests/fase3d-motor.test.mjs` prueba el modelo de planificación, reloj y puntuación sin base de datos. Antes de publicar el motor, ejecutar en una base Supabase de pruebas el flujo real con JWT independientes, y comprobar en particular:

- Doble avance en dos conexiones para la misma versión y una respuesta concurrente al vencer el plazo.
- Pausa y recuperación al refrescar, incluidos un autor desconectado y un votante que vuelve durante el plazo.
- Ausencias, empate con votos y cero votos, conservación del puesto y multiplicador final.
- Visibilidad por rol, ausencia de lectura directa y arbitraje de votos duplicados.
- Límite del catálogo y persistencia de una partida completa con 25 participantes.

El propietario confirmó que las migraciones de aforo libre, 3C, catálogo y motor 3D ya se aplicaron en el proyecto de producción.

### Prueba de integración desde el repositorio

En un proyecto Supabase de pruebas con las migraciones ya aplicadas y Auth anónimo habilitado, configure `ADRIA_TEST_SUPABASE_REF` y `ADRIA_TEST_SUPABASE_KEY` con su referencia y clave publicable. Ejecute:

```sh
node --test tests/fase3d-supabase.test.mjs
```

La prueba bloquea el proyecto de producción conocido, espera los plazos del servidor y puede tardar varios minutos. Usa cuatro identidades anónimas en total y cierra su sala en el bloque de limpieza. Sin esas variables, la prueba se omite.

## Interfaz de la fase 3E

En la sala de espera, «Jugar tres rondas» congela el grupo con `start_game` y muestra
las cinco luces antes de solicitar `match_command('start', version)`. Si se recarga
en ese intervalo, el anfitrión puede volver a lanzar la partida preparada. El
piloto previo se conserva como alternativa desde ese estado.

La TV pide el avance al vencer un plazo. El anfitrión continúa manualmente desde
la revelación de cada tanda y desde la clasificación. Las siguientes rondas
repiten la secuencia de salida antes de abrir el plazo en Supabase. Los móviles
recuperan el estado de su envío y de su voto mediante su vista autenticada.
El servidor confirma si se envió una respuesta, sin devolver su texto en
`my_question`. Los borradores de respuesta sin confirmar viven en el dispositivo
mientras la pregunta sigue abierta.

Las simulaciones del modelo y del adaptador de RPC no modifican la base de datos. Para
validar una partida real falta ejecutar la interfaz con las migraciones ya
aplicadas, una TV y móviles con sesiones independientes, y comprobar en particular
el avance automático, la restauración de una votación y el podio final.

### Votación secuencial

La migración `20261208030000_fase3e_voto_secuencial.sql` requiere aforo libre,
votación 3C, ampliación del catálogo y motor 3D. Actualiza las RPC en su sitio y
mantiene sus firmas, permisos y canal privado Realtime. Las partidas iniciadas
antes de aplicarla conservan las tandas simultáneas. Las nuevas guardan el duelo
activo y el orden A/B en `match_runs`; la agrupación de hasta tres duelos se
mantiene como parte del calendario.

`get_match_view` proyecta únicamente el duelo activo en las etapas `question`,
`option_a`, `option_b`, `voting` y `reveal`. En las tres primeras fases, la
pregunta aparece para todos los participantes y Supabase abre cada etapa tras
2,5 segundos de exposición. Solo llegan a los clientes las opciones ya visibles.
No llegan autoría, recuentos ni puntos antes de revelar. El único voto individual
visible es el propio. La TV recibe un indicador de que votaron todos los elegibles.

La TV pide el avance por RPC. Supabase valida versión, pausa, plazo y, para el
cierre anticipado, que cada participante elegible haya votado. Los autores
quedan fuera del recuento y una desconexión no cambia el grupo elegible. El
anfitrión confirma el paso al siguiente duelo después del resultado. Si faltan
respuestas o no hay votantes elegibles, el motor pasa directamente de la
presentación al resultado según las reglas existentes. En cada anuncio Realtime
se vuelve a consultar la proyección autorizada. Al recargar se recupera la etapa
persistida.

`node --test tests/voto-secuencial.test.mjs` ejecuta las migraciones y las RPC
reales en PostgreSQL local embebido (PGlite), con Auth y Realtime simulados.
No conecta con ningún proyecto Supabase. Tras aplicar la migración coordinada,
queda por validar el orden de los avisos privados, la latencia entre dispositivos
y la concurrencia con sesiones reales.
