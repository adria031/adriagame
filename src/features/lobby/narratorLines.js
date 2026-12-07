/**
 * A single unseen comedic narrator. No human host or on-screen presenter.
 * All instructions are based on PUBLIC game phases; never reads hidden answers.
 */
export const NARRATOR_LINES=Object.freeze({
  lobby:[
    '¡Bienvenidos! Escanead el código con vuestro móvil. Prometo que no cobra comisión.',
    'Un móvil por cabeza. No vale compartir cerebro, que luego pasa lo que pasa.',
  ],
  intro:[
    '¡Vamos allá!',
  ],
  answering:[
    '¡A escribir!',
    '¡Que empiece el ingenio!',
  ],
  question:[
    'Atención, que llega el duelo. Dos respuestas. Una dignidad en juego.',
  ],
  voting:[
    '¡A votar! Elegid la respuesta más divertida. Y no, no podéis votar por vuestro ego.',
    '¡Votación abierta! La democracia nunca había estado tan poco preparada.',
  ],
  reveal:[
    '¡Llegó el veredicto! Si habéis perdido, siempre podéis culpar al sofá.',
  ],
  scoreboard:[
    '¡Así va la cosa!',
  ],
  tiebreak:[
    '¡Tenemos empate! Se decide con una pregunta extra. Aquí nadie se libra fácilmente.',
  ],
  podium:[
    '¡Tenemos ganador!',
  ],
  postgame:[
    '¿Otra ronda, campeonato o terminamos? Votad desde vuestro móvil. Sin presión. Bueno, un poquito.',
  ],
});
export function narratorLine(scene, variation = 0) {
  const options=NARRATOR_LINES[scene];
  if(!options) return null;
  return options[Math.abs(Number(variation)||0)%options.length];
}
export function narratorCueKey({gameId,roomId,scene,round,turn}={}){
  if(!NARRATOR_LINES[scene])return null;
  const anchor=gameId || roomId;
  if(!anchor)return null;
  return [anchor,scene,round??0,turn??0].join(':');
}
