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
