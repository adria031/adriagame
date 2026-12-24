import { useEffect } from 'react';
import { QUIP_LIGHT, emitStage } from './stageBus.js';

// Pullitas del presentador en la tele durante los juegos (fuera de las pantallas propias de La Gran Fiesta).
// Cada momento tiene una o varias locuciones en public/media/voice/pullas/<archivo>.mp3; si falta una, no suena.
// Textos en docs/pullas-locuciones.md.
export const QUIPS = Object.freeze({
  unanime: ['unanime_1', 'unanime_2', 'unanime_3', 'unanime_4'],
  empate: ['empate', 'empate_2', 'empate_3'],
  sin_votos: ['sin_votos', 'sin_votos_2', 'sin_votos_3'],
  gana_casa: ['gana_casa', 'gana_casa_2', 'gana_casa_3'],
  dibujo_arrasa: ['dibujo_arrasa', 'dibujo_arrasa_2', 'dibujo_arrasa_3'],
  dibujo_empate: ['dibujo_empate', 'dibujo_empate_2'],
  dibujo_vacio: ['dibujo_vacio', 'dibujo_vacio_2'],
  mentira_cuela: ['mentira_cuela', 'mentira_cuela_2', 'mentira_cuela_3'],
  nadie_verdad: ['nadie_verdad', 'nadie_verdad_2', 'nadie_verdad_3'],
  nadie_acierta: ['nadie_acierta', 'nadie_acierta_2', 'nadie_acierta_3'],
  todos_aciertan: ['todos_aciertan', 'todos_aciertan_2', 'todos_aciertan_3'],
  racha: ['racha', 'racha_2', 'racha_3'],
  ultimo: ['ultimo_1', 'ultimo_2', 'ultimo_3', 'ultimo_4'],
  lider: ['lider', 'lider_2', 'lider_3'],
  empate_arriba: ['empate_arriba_1', 'empate_arriba_2'],
  igualado: ['igualado_1', 'igualado_2'],
  clasificacion: ['clasif_1', 'clasif_2'],
});

let playing = null;
// Para que no cansen: cada momento suena como mucho una vez cada 2 minutos, nunca dos pullas en menos de 25 s,
// y si hay varias locuciones del mismo momento no se repite la última.
const EVENT_GAP = 90000, ANY_GAP = 25000;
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
  const third = [...list].sort((a, b) => b.points - a.points)[2];
  // Cada clasificación tiene su comentario según cómo va la cosa; si no hay nada especial, uno al azar.
  if (top.length >= 2 && top[0].points > 0) return 'empate_arriba';
  const runaway = top.length === 1 && second && top[0].points >= 1.5 * Math.max(1, second.points);
  if (runaway) return hash(salt) % 2 ? 'lider' : 'ultimo';
  const close = top.length === 1 && third && top[0].points > 0 && top[0].points - third.points <= top[0].points * 0.15;
  if (close) return 'igualado';
  return ['ultimo', 'clasificacion', 'ultimo', 'clasificacion'][hash(salt) % 4];
}
