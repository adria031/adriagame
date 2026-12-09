# La Gran Fiesta · informe de entrega (9 dic 2026)

Rama `feat/fiesta` (sale de `feat/dibujalo`). No está fusionada con `main` y no se ha tocado la estética de los tres modos existentes.

## Estado

| Bloque | Estado |
|---|---|
| Sincronización de Respóndelo con producción | Hecho. El repositorio reproduce producción: 104 funciones con la misma huella MD5 (`bcb2df35…`). No se ha tocado producción. |
| Enganche común de los motores | Hecho y probado en local. |
| Orquestador de Fiesta (servidor) | Hecho y probado en local. |
| Pantallas de TV y móvil, La Bola | Hecho y probado en el navegador (4, 6 y 8 jugadores). |
| Gráficos, vídeo y efectos de sonido | Hecho. |
| Locuciones | Pendiente (10 dic, créditos de ElevenLabs). El juego funciona completo sin ellas. |
| Migraciones en producción | Aplicadas (9 dic, 15:00). Huella verificada: 133 funciones, `6918227a…`, idéntica al entorno aislado. |
| Preview de Vercel | Activa: https://adriagame-party-mfkyobegi-adria031s-projects.vercel.app (rama `feat/fiesta`, estado READY). |
| Validación remota en producción | Hecha (9 dic, 15:10): 32 de 32. Fiesta completa con los motores reales (incluido un Doble o nada salido al azar) y los cuatro modos desde la misma sala (7BAC4F) con los mismos jugadores, personajes y accesorios. |
| Limpieza | Hecha: solo la sala de prueba 7BAC4F (2 partidas de Adivínalo, su Fiesta y sus partidas en cascada) y sus 5 identidades `QA-FIESTA-*`. |
| Partidas existentes | Sin cambios: antes y después, 63 salas, 70 jugadores, 17 partidas de Respóndelo, 3 de Dibújalo, 0 de Adivínalo, 4 archivadas y 144 usuarios, con huellas MD5 de salas y jugadores idénticas. |

## Servidor

- `20261209211500_sincroniza_produccion_respondelo.sql`: deja en el repositorio las 10 funciones de Respóndelo tal como están en producción y elimina `postgame_continue`, que no existe en producción y no usa ningún componente. Es solo para el repositorio: no hace falta aplicarla en producción.
- `20261209211600_fiesta_enganche_motores.sql`: cada motor expone su paso de creación (`respondelo_create`, `quiz_create`, `draw_launch` con `draw_default_timings`) y su inicio suelto lo usa, así que el modo suelto hace exactamente lo mismo. Las partidas de Fiesta llevan `fiesta_stage`. El Respóndelo jugado en una Fiesta no cuenta para el campeonato de Respóndelo.
- `20261209211700_fiesta_orquestador.sql`: tablas en `game_private` (partida, jugadores, minijuegos, estrellas, candidatos, votos y premios) y RPC `fiesta_start`, `fiesta_state`, `fiesta_tick`, `fiesta_send`, `fiesta_command`, `fiesta_leave` y `fiesta_recover`.
  - **Fases:** bienvenida, desfile, reglas, bola, caída, sorpresa, anuncio, minijuego, clasificación y la final por categorías (intro, presentación, votación y revelación), seguidas del podio, los premios y el final.
  - **La Bola:** el servidor decide la casilla y la semilla. El destino no se revela hasta soltarla y solo quien suelta la bola puede hacerlo. Sorpresas: 25 %, como máximo una de cada tipo.
  - **Estrellas:** 10-8-6-5-4-3-2-1. Los empates reciben las de la posición más alta. El ausente recibe la última posición. Doble o nada las duplica.
  - **Final:** 6-4-2 por categoría, sin poder votarse a sí mismo, con los autores ocultos hasta la revelación. Una categoría con menos de 2 candidatos se salta.
  - **Premios:** Picasso, Engaño, Cerebrito, Payaso, Remontada y Alma de la fiesta. Se comparten en caso de empate.
  - **Robustez:** idempotencia por versión de fase y claves primarias. Si un motor no puede arrancar, por ejemplo por faltar jugadores, el minijuego se salta y la Fiesta sigue.

## Pantallas

- **TV:**
  - Fiesta solo sustituye las pantallas de antes, entre y después de los minijuegos; durante cada minijuego se ven las suyas de siempre.
  - Control manual de respaldo: espacio pausa o reanuda y la flecha derecha avanza.
  - Transición propia al entrar en cada minijuego.
- **La Bola:** la física es determinista (`src/features/fiesta/ballPhysics.js`). Las pantallas buscan la primera semilla, a partir de la recibida, que acaba en la casilla decidida. Las pruebas cubren todas las combinaciones de casillas tapadas, y una TV recargada retoma la caída en el mismo punto.
- **Móvil:**
  - «¡Te están presentando!» durante el desfile y «¡Suelta la bola!» para quien va último.
  - Votación de la final sin el candidato propio.
  - Posición y estrellas propias, y premios al final.
- **Presentador:** guion completo en `src/features/fiesta/presenter.js`.
  - Habla solo en Fiesta y nunca durante los minijuegos.
  - Si un audio falta, la pantalla sigue con su duración y la música se atenúa mientras habla.
  - Las 81 locuciones van en `public/media/voice/fiesta/<archivo>.mp3`, con los nombres del documento.

## Recursos nuevos

- **`public/media/fiesta/`:** logo, estrella (normal y pequeña), cartel «¡Ya jugado!», rótulos de Doble o nada y Rebote, iconos de casillas sorpresa, de los 3 modos, de las 3 categorías y de los 6 premios.
- **`public/media/bg/fondo_fiesta_loop.mp4`** con su póster, y **`public/media/transitions/transicion_fiesta.webm`** (con transparencia, 1,8 s).
- **Efectos sintetizados:** clavija, caída en la casilla, estrellas, sorpresa, redoble y fanfarria.

## Pruebas

- Suite completa: 84 de 85 en verde (1 omitida, como antes).
- `tests/fiesta.test.mjs`: Fiesta completa con los tres motores reales en PGlite para 4, 5, 6 y 8 jugadores.
  - Modos sueltos intactos.
  - Arranque con 4 a 8 jugadores.
  - Ningún modo se repite.
  - Estrellas e idempotencia.
  - Doble o nada y Rebote.
  - Desconexión a mitad de Fiesta.
  - Votos propios rechazados y autores ocultos.
- `tests/fiesta-bola.test.mjs`: determinismo y trayectoria natural a cada casilla con cualquier tablero.
- `tests/fiesta-presentador.test.mjs`: guion, comentarios de clasificación y estrellas de la final.
- **Navegador**, con TV y móviles reales en el entorno aislado (`scripts/entorno-aislado/fiesta.mjs`):
  - 4 jugadores: completa, 0 errores.
  - 6 jugadores: completa, 0 errores.
  - 8 jugadores: completa, 0 errores, con un Doble o nada real y las tres categorías de la final.
  - Incluye una recarga de la TV y de un móvil a mitad de minijuego: ambos vuelven donde estaban.
- **Validación remota** (`docs/operations/fiesta/validacion-remota.sql`): ensayada en local, 23 de 23 en verde. La limpieza (`limpieza-validacion.sql`) también está ensayada.
- **Reversión** (`docs/operations/fiesta/rollback.sql`): aplicar Fiesta y revertir deja exactamente las 104 funciones de producción (`bcb2df35…`). Tras aplicar las migraciones, la huella esperada es de 133 funciones (`6918227a…`).

## Recursos gráficos: revisión del 9 dic (tarde)

- Los 20 gráficos de Fiesta, el fondo y la transición existen, son archivos válidos, tienen los nombres que usa el código y se incluyen intactos en la compilación. La Preview los sirve con `image/png`.
- Las imágenes rotas de las capturas anteriores venían de la partida de 4 jugadores, que se capturó antes de crear los gráficos. Esas capturas se han sustituido.
- Prueba nueva sin navegador, `tests/fiesta-recursos.test.mjs`: cada nombre usado en el código, incluidos los compuestos (`icono_*`, `premio_*` y `rotulo_*`), tiene su PNG válido con tamaño real, y la compilación contiene los mismos bytes.
- Auditoría nueva en el navegador, `scripts/entorno-aislado/auditoria-imagenes.mjs`, que se ejecuta en cada captura de `fiesta.mjs`. Detecta:
  - `<img>` rotas o sin cargar;
  - `<image>` del tablero de La Bola que no se pueden decodificar;
  - respuestas HTTP de error y peticiones fallidas.
- Importante: un archivo que falta no da error HTTP, porque la aplicación devuelve la página con un 200, así que la auditoría comprueba el tipo y la decodificación. Se probó escondiendo un icono: lo detectó en 5 pantallas. La partida termina con error si encuentra cualquier fallo.
- Capturas nuevas, con 0 problemas:
  - 4 jugadores: 76 pantallas, 262 imágenes y 84 del tablero;
  - 5 jugadores con Doble o nada y Rebote: 88 pantallas, 306 imágenes y 158 del tablero.
  - Informes en `docs/screens/fiesta-20261209/auditoria_*.json`.

## Capturas de sorpresas

Partida de 5 jugadores con Doble o nada en el primer lanzamiento y Rebote en el segundo (`docs/screens/fiesta-20261209/j5_sorpresas_*`): caída a la casilla x2, rótulo, nueva caída y anuncio «¡Vale doble!»; caída a Rebote, bola disparada hacia arriba y nueva caída. El minijuego doble repartió 20, 16, 12…

## Motores compartidos

Fiesta crea cada minijuego con la misma función de creación que usa el modo suelto (`respondelo_create`, `quiz_create`, `draw_launch`), y durante el minijuego usa las mismas RPC de estado, envío y avance. La validación en producción comprueba que la configuración es idéntica dentro y fuera de la Fiesta: tiempos y cadenas de Dibújalo, 15 preguntas de Adivínalo y 10 duelos de Respóndelo con 4 jugadores. Una corrección en un motor llega a los dos sitios a la vez.

## Pendiente

1. Prueba personal de los cuatro modos en la Preview. No se hacen más cambios hasta entonces.
2. 10 dic: 5 locuciones de prueba para aprobar tono y velocidad, y después las 76 restantes.
3. `feat/fiesta` sigue sin fusionar con `main`.

## Sin máximo de jugadores (9 de diciembre, 18:20)

- Migración `sin_limite_jugadores` aplicada en producción con autorización del propietario.
- Dibújalo y La Gran Fiesta: desde 3 jugadores y sin máximo (la sala admite 16). De 4 a 8 jugadores no cambia nada.
- Del 9.º puesto en adelante, cada minijuego de la Fiesta da 1 estrella.
- Respaldo previo: huellas de las 5 funciones afectadas y de las 5 restricciones. La vuelta atrás (`docs/operations/fiesta/rollback-sin-limite.sql`) restaura exactamente las mismas huellas que tenía producción.
- Datos antes y después: 63 salas, 70 jugadores, 3 partidas de Dibújalo, 0 Fiestas, 17 partidas; 133 funciones; permisos sin cambios.
- Pruebas locales: Fiesta completa con 3, 4, 6, 8 y 12 jugadores; Fiesta con 16 jugadores hasta el tercer minijuego; Dibújalo suelto con 3 y 16 jugadores; 0 imágenes rotas.
