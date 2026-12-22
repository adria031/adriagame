# Plató: tic-tac, cabeceras de juego y el móvil en el show

## Tic-tac y bocina (tele)
- `public/media/sfx/tic.mp3` y `bocina.mp3` (ElevenLabs, efectos de sonido).
- Suenan solo en la tele y solo con los efectos activados (se activan con el primer toque al anfitrión).
- `GameTimer` con `sfx`: tic en los 5 últimos segundos y bocina si la cuenta llega sola a cero
  (si todos terminan antes, no suena). Activado en escribir/votar de Respóndelo, responder de Adivínalo,
  escribir/votar de Mentiroso, dibujar/votar de Dibújalo y La Bola / votación final de La Gran Fiesta.

## Cabeceras de juego (tele)
- `src/ui/intro/GameIntro.jsx`: icono, título letra a letra, lema, concursantes y voz (~6 s).
- Juego suelto: suena al pulsarlo en la sala y después se lanza la partida (no cambia ningún tiempo del servidor).
- La Gran Fiesta: aparece en «announce» cuando ya se ha visto caer la bola, sin voz propia (habla La Bola).
- Locuciones en `public/media/voice/intros/` (voz «Presentador Adria Game», eleven_v3):
  - intro_respondelo: «¡Señoras y señores… empieza Respóndelo! ¡Gana la respuesta más graciosa!»
  - intro_adivinalo: «¡Dedos preparados… llega Adivínalo! ¡Aquí gana el más rápido!»
  - intro_mentiroso: «Shhh… ¡empieza Mentiroso! Aquí nadie dice la verdad.»
  - intro_dibujalo: «¡Lápices fuera… es la hora de Dibújalo! ¡Que nadie se ría de tu arte!»

## El móvil en el show
- `src/features/player/showMoments.js` (lógica) y `src/ui/show/ShowMoments.jsx` (pantallas).
- Revelación: «¡Redoble…!» con los colores parpadeando a la vez en todos los móviles (marcados por el reloj)
  y vibración; después, el resultado propio (acierto, votos de tu respuesta, mentira colada…) con vibración
  distinta para ganar o perder.
- Final: corona y confeti en el móvil de quien gana, «¡Ha ganado …!» en el resto. En La Gran Fiesta, redoble
  en todos los móviles justo antes de que el podio de la tele descubra al campeón.
- Ficha personal: puesto, puntos o estrellas, premios de la Fiesta y lo mejor de la partida (mejor respuesta,
  aciertos, racha, mentiras coladas, votos a tus dibujos).
- Solo muestra datos que el servidor ya manda a ese móvil; no asigna puntos. En Respóndelo el móvil recuerda
  qué duelos ha contestado para saber cuál es su respuesta al revelar.
- En iPhone no hay vibración (Safari no la permite); el resto se ve igual.

## Personajes vivos (tele)
- Mismos 20 dibujos; solo movimiento (`PlayerPortrait mood=…`): `win` salta, `lose` se encoge y se apaga un momento,
  `dance` baila (primero en clasificación y podio), `pop` aparecen uno a uno (quién ha votado).
- Revelaciones de Respóndelo, Adivínalo, Mentiroso y Dibújalo; clasificación, podio y premios de la Fiesta.

## Música de tensión (tele)
- Mientras un marcador con `sfx` esté en sus últimos 10 segundos, el tema suena un 7 % más rápido y un poco más alto;
  vuelve a lo normal al acabar la cuenta o cambiar de fase.

## Resumen de la partida (tele, juegos sueltos)
- `src/features/recap/recap.js` apunta en la tele los mejores momentos de cada revelación; `src/ui/recap/Recap.jsx`
  los enseña al acabar (antes del podio, ~20-30 s, con «Saltar resumen»). No sale en La Gran Fiesta (ya tiene su final).
- Respuesta de la partida, el más votado, el patinazo, la mentira que más coló, el detective, el dibujo estrella,
  el artista, el cerebrito y la racha más larga (como mucho 4; si hay menos de 2, no hay resumen).

## Modo abuelo (móvil + servidor)
- Botón «Modo abuelo» en el móvil: al entrar, en la sala de espera y en la ayuda «?» de cada juego. Se guarda en ese móvil.
- Letra grande solo en ese móvil (`src/features/player/bigText.css`: crecen los textos, no botones, personajes ni lienzo).
- Mientras algún jugador activo lo tenga, la sala da un 50 % más de tiempo para escribir, responder, dibujar y votar
  en los cuatro juegos (también en La Gran Fiesta). Migración `20261222100000_modo_abuelo.sql`
  (rollback: `docs/operations/modo-abuelo/rollback.sql`). La tele lo avisa en la sala de espera.

## Más inmersión (22 dic)
- Luces de plató (`src/ui/stagefx/StageFx.jsx`): penumbra con focos que barren en los últimos 10 s de cada cuenta
  atrás, destello dorado o rojo con las pullitas (`QUIP_LIGHT` en `stageBus.js`).
- Foco al protagonista (`useSpotlight`): unanimidad en Respóndelo, dibujo que arrasa, mentira que engaña a varios y
  el único que acierta en Adivínalo (3+ jugadores).
- Entrada triunfal en la sala de espera: banda con el personaje y «¡Llega a la fiesta… Nombre!» (de uno en uno).
- 3, 2, 1… ¡YA!: tras la cabecera de cada juego suelto (la partida arranca al «¡YA!») y en los últimos 3,6 s de
  «Cómo se juega» en La Gran Fiesta, también en los móviles con vibración. El móvil enseña «¡YA!» al empezar un juego suelto.
- En directo: mientras se escribe, vota, dibuja o responde, quien falta sale apagado y quien termina da un saltito
  (Mentiroso, Dibújalo, Adivínalo y la escritura de Respóndelo; la votación de Respóndelo no tiene ese dato).
- Créditos finales: botón «Créditos» en todos los podios; protagonistas, campeón, premios, mejores frases, la mentira
  de la noche, el cerebrito y un equipo técnico de broma. «Cerrar créditos» para salir.
