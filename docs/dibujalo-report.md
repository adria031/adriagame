# Dibújalo · informe de entrega (9 de diciembre de 2026)

**Rama:** `feat/dibujalo` (no se ha fusionado con `main`).
**Preview de Vercel:** https://adriagame-party-ikwj3zx12-adria031s-projects.vercel.app (commit `3c5d1b2` y posteriores).
**Supabase:** proyecto principal `nmlrnofzevmzfizsyaxp`.

## Estado

Dibújalo está completo y es jugable de principio a fin, en TV y en móvil, con entre 4 y 8 jugadores:

frase inicial → dibujo → descripción → … → títulos falsos → votación por cadena → revelación → carrusel de la cadena → clasificación → podio.

Desde el podio se puede elegir revancha, campeonato o cambiar de juego, y también finalizar la sesión. Respóndelo y Adivínalo siguen funcionando igual, y se puede cambiar de un modo a otro sin perder la sala, los jugadores ni los personajes.

## Punto de partida real

- Al empezar, las 8 migraciones de Dibújalo **ya estaban aplicadas en producción**, aunque el informe anterior decía lo contrario. Se comprobó, función por función (comparando el MD5 del código), que producción coincidía exactamente con el repositorio.
- El motor de servidor (cadenas, títulos, votación, puntuación, RPC y vista) ya existía y estaba probado. **No se rehízo.** Solo se corrigió lo que fallaba y se completó lo que faltaba.
- **Desajuste ajeno a Dibújalo.** Varias funciones de Respóndelo son distintas en producción y en el repositorio: hay cinco migraciones aplicadas en producción que no tienen su archivo en el repositorio (`randomizar_preguntas_por_partida`, `ritmo_escritura_y_votacion`, `votacion_25_segundos`, `aleatoriedad_concurso_y_final` y `priorizar_preguntas_no_usadas_en_sala`). Además, `postgame_continue` está en el repositorio pero no en producción. No se ha tocado; convendría volcar esas migraciones al repositorio.

## Cambios realizados

### Servidor (migraciones nuevas, aplicadas en producción)

| Migración | Qué hace |
|---|---|
| `20261209211300_dibujalo_ajustes` | **Trampa de «¡Clavado!» corregida.** El primer dibujante conoce la frase original y además escribe títulos falsos de esa cadena, así que podía copiarla y sumar 500 puntos. Ahora ni él ni el autor de la frase pueden ganar «¡Clavado!». **`draw_state`** entrega a la TV, durante la revelación, los premios de todos los jugadores, para animar los puntos. Cada móvil sigue viendo solo los suyos. |
| `20261209211400_dibujalo_frases_v2` | **Nuevo banco de 200 frases** escritas a mano, de 60 caracteres como máximo y sin repeticiones. El banco anterior era combinatorio: 68 frases superaban los 60 caracteres (y «Sorpréndeme» las cortaba a medias) y muchas se repetían («Una abuela con botas de goma…» ×10). **Las frases antiguas no se borran:** se marcan como inactivas (`active = false`). `draw_create` da prioridad a las frases que todavía no han salido en esa sala. |

Las dos migraciones son compatibles con partidas en curso. Después de aplicarlas se verificó, comparando los MD5, que producción coincide con lo probado en local.

**Reversión:** `docs/operations/dibujalo/rollback-ajustes.sql`. Restaura `draw_score`, `draw_state` y `draw_create` tal como estaban (verificadas contra producción) y reactiva el banco de frases inicial.

### Interfaz

- **Lienzo**
  - Pasa a 4:3 (1000×750 lógico), la misma proporción que la zona del marco, que es de 1200×900.
  - Usa la paleta exacta del encargo, con los mismos colores que las manchas PNG.
  - El botón de rehacer tiene ahora el mismo estilo que el resto de herramientas.
- **TV**
  - Introducción con las cuatro fases ilustradas.
  - Cabecera legible: antes el título salía crema sobre crema y no se veía.
  - Dibujo y hasta seis opciones a la escala del escenario de 1920×1080.
  - Los sellos «¡ORIGINAL!» y «¡COLÓ!» ya no tapan el texto. Antes ocupaban toda la ficha.
  - Las opciones descartadas se apagan con un fundido sin mover el texto.
  - Puntos animados encima del retrato de cada jugador.
  - Carrusel de la cadena con el autor de cada paso y la indicación «Paso N de M».
  - Ocho frases graciosas que rotan cada 8 segundos durante el dibujo.
  - El botón «Volver al podio» ahora es visible.
- **Móvil**
  - «Sorpréndeme» ya no deja ver la frase sugerida hasta que se pulsa.
  - Botones con el estilo del juego.
  - Confirmaciones con el personaje del jugador.
  - Votación con tarjetas grandes, con el mismo número y color que en la TV. Antes, con textos de 60 caracteres en 360 px, la letra salía a unos 9 px.
  - Resultado de cada cadena: puntos, «¡Acertaste!», «¡Tu texto coló X veces!» y «¡Clavado!».
- **Sonido:** efectos nuevos de inicio de fase, sello y carrusel. El volumen y la duración cumplen las pruebas de sonido existentes. No hay locuciones; se reservan para Fiesta.
- **Sala de espera:** se conserva el cambio de distribución hecho con ChatGPT (QR a la izquierda y Fiesta debajo de los tres modos). Se ha comprobado visualmente con 4 jugadores a 1920×1080 y con 8 jugadores a 1366×768.
- **Gráficos:** no se ha modificado ningún PNG original.

## Pruebas

### Automáticas

`node --test tests/*.test.mjs`: **67 aprobadas, 0 fallidas y 1 omitida** (la misma que ya estaba omitida).

Pruebas nuevas:

- Premios visibles para la TV y no para los móviles.
- Nadie que conozca la frase original puede ganar «¡Clavado!».
- Banco de frases: 200 frases únicas, activas, de 60 caracteres como máximo y sin borrados.
- Paleta y proporción del lienzo.

### Entorno aislado

Se montó un entorno aislado con Postgres 16 local, al que se aplicaron las 56 migraciones del repositorio con su orden de producción, más una pasarela de pruebas compatible con la API de Supabase. La pasarela solo implementa la autenticación anónima y las RPC; no hay tiempo real, así que la sala se refresca cada 15 segundos.

Sobre ese entorno se jugaron estas partidas en Chrome real, de principio a fin y sin errores de JavaScript:

| Partida | Resoluciones (TV / móvil) | Resultado |
|---|---|---|
| 4 jugadores | 1920×1080 / 390×844 | Completa. Comodín de un jugador que no envía la frase, borrador autoguardado de un jugador que no confirma el dibujo y exclusiones de voto correctas. |
| 6 jugadores (cadenas de 6 pasos) | 1920×1080 / 390×844 | Completa. Después, **paso a Adivínalo** desde el podio: la pregunta aparece en TV y en móvil. |
| 4 jugadores | 1920×1080 / 390×844 | Completa, **campeonato** acumulado y **revancha** (se crea la segunda partida). |
| 4 jugadores | 1920×1080 / 390×844 | Completa y **paso a Respóndelo**: escritura en TV y en móvil. |
| 8 jugadores, textos de 60 caracteres y 5–6 opciones | 1366×768 / 360×740 | Completa, dos veces (antes y después de las últimas correcciones), y **paso a Respóndelo**. |

Además, se jugaron partidas reales de **Adivínalo** (3 preguntas con respuesta y revelación) y de **Respóndelo** (escritura, duelo, votación y veredicto) para tener capturas reales de los tres modos.

### Producción

Se ejecutó `docs/operations/dibujalo/validacion-remota.sql` en Supabase: una partida completa con un anfitrión y 4 jugadores anónimos de prueba (`QA-DIBUJALO-*`), usando exclusivamente las RPC públicas. **Las 16 comprobaciones fueron correctas:**

- sala, cuatro jugadores e inicio;
- 16 de 16 turnos;
- votos de las 4 cadenas, con 2 jugadores excluidos en cada una;
- puntos y clasificación;
- campeonato;
- frases del banco nuevo;
- cierre de la sala.

Después, `limpieza-validacion.sql` borró **solo** esos datos: 1 sala y 5 identidades. Se comprobó que no quedaba ningún jugador de prueba y que el total de partidas de Dibújalo volvía a ser 3, como antes de la prueba.

## Capturas

Están en `docs/screens/entrega-20261209/`:

- `dibujalo-4j-1920x1080-390x844/`: todas las pantallas de TV y móvil.
- `dibujalo-8j-1366x768-360x740-textos60/`: las mismas pantallas con 8 jugadores y textos de 60 caracteres.
- `adivinalo/` y `respondelo/`: partidas reales.
- `sala-y-cambios/`: la sala de espera nueva, el selector de personajes, el campeonato y los cambios de modo desde el podio.

## Limitaciones y pendientes

- **Safari:** no se ha probado. En esta prueba se usó Chrome. Las transiciones WebM con transparencia ya tienen una alternativa en CSS para Safari, pero conviene comprobarlo en un iPhone y en una TV reales.
- **Dispositivos físicos:** las pruebas de navegador se hicieron en el entorno aislado. El entorno de trabajo no puede conectarse a Supabase ni a Vercel desde un navegador. En producción, el motor se validó directamente por SQL con las mismas RPC. **Falta probarlo en persona con la Preview.**
- **Partida abierta en producción:** hay una partida de Dibújalo abierta, anterior a este trabajo y probablemente de una prueba de Codex. No se ha tocado.
- **Desajuste de migraciones de Respóndelo** entre el repositorio y producción: ver el apartado «Punto de partida real».
- **Fiesta:** no se ha empezado, como se pidió.
