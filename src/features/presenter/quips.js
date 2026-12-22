import { useEffect } from 'react';
import { QUIP_LIGHT, emitStage } from './stageBus.js';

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
// Para que no cansen: cada momento suena como mucho una vez cada 2 minutos, nunca dos pullas en menos de 25 s,
// y si hay varias locuciones del mismo momento no se repite la última.
const EVENT_GAP = 120000, ANY_GAP = 25000;
const lastByEvent = new Map(), lastFile = new Map();
let lastAny = 0;
const hash = text => [...String(text)].reduce((sum, char) => (sum * 31 + char.charCodeAt(0)) >>> 0, 7);

// Suena la pullita del momento «event» una sola vez por «key» (y nunca encima de otra).
export function useQuip(key, event, delay = 600) {
  useEffect(() => {
    const files = QUIPS[event];
    if (!key || !files) return;
    const timer = setTimeout(() => {
      if (QUIP_LIGHT[event]) emitStage({ type: 'flash', color: QUIP_LIGHT[event], key });
      if (playing && !playing.ended && !playing.paused) return;
      const now = Date.now();
      if (now - lastAny < ANY_GAP || now - (lastByEvent.get(event) ?? 0) < EVENT_GAP) return;
      const options = files.length > 1 ? files.filter(name => name !== lastFile.get(event)) : files;
      const file = options[hash(key) % options.length];
      lastAny = now;
      lastByEvent.set(event, now);
      lastFile.set(event, file);
      const voice = new Audio('/media/voice/pullas/' + file + '.mp3');
      playing = voice;
      void voice.play().catch(() => {});
    }, delay);
    return () => clearTimeout(timer);
  }, [key, event, delay]);
}

// Foco al protagonista: unos segundos después de la revelación, la tele se oscurece y lo ilumina en grande.
export function useSpotlight(key, player, title, delay = 2200) {
  useEffect(() => {
    if (!key || !player) return undefined;
    const timer = setTimeout(() => emitStage({ type: 'spot', key, player, title }), delay);
    return () => clearTimeout(timer);
  }, [key]); // eslint-disable-line react-hooks/exhaustive-deps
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
