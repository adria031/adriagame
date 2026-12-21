import { useEffect } from 'react';

// Pullitas del presentador en la tele durante los juegos (fuera de las pantallas propias de La Gran Fiesta).
// Cada momento tiene una o varias locuciones en public/media/voice/pullas/<archivo>.mp3; si falta una, no suena.
// Textos en docs/pullas-locuciones.md.
export const QUIPS = Object.freeze({
  unanime: ['unanime_1', 'unanime_2'],
  empate: ['empate'],
  sin_votos: ['sin_votos'],
  gana_casa: ['gana_casa'],
  dibujo_arrasa: ['dibujo_arrasa'],
  dibujo_empate: ['dibujo_empate'],
  dibujo_vacio: ['dibujo_vacio'],
  mentira_cuela: ['mentira_cuela'],
  nadie_verdad: ['nadie_verdad'],
  nadie_acierta: ['nadie_acierta'],
  todos_aciertan: ['todos_aciertan'],
  racha: ['racha'],
  ultimo: ['ultimo_1', 'ultimo_2'],
  lider: ['lider'],
});

let playing = null;
const hash = text => [...String(text)].reduce((sum, char) => (sum * 31 + char.charCodeAt(0)) >>> 0, 7);

// Suena la pullita del momento «event» una sola vez por «key» (y nunca encima de otra).
export function useQuip(key, event, delay = 600) {
  useEffect(() => {
    const files = QUIPS[event];
    if (!key || !files) return;
    const file = files[hash(key) % files.length];
    const timer = setTimeout(() => {
      if (playing && !playing.ended && !playing.paused) return;
      const voice = new Audio('/media/voice/pullas/' + file + '.mp3');
      playing = voice;
      void voice.play().catch(() => {});
    }, delay);
    return () => clearTimeout(timer);
  }, [key, event, delay]);
}

// Comentario de la clasificación: al último, o al líder si va muy destacado. Alterna para no repetirse.
export function scoresQuip(ranking, salt) {
  const list = ranking ?? [];
  if (list.length < 3) return null;
  const top = list.filter(item => item.rank === 1);
  const second = list.find(item => item.rank > 1);
  const runaway = top.length === 1 && second && top[0].points >= 1.5 * Math.max(1, second.points);
  return runaway && hash(salt) % 2 ? 'lider' : 'ultimo';
}
