import { useSyncExternalStore } from 'react';

// «Modo abuelo» en el móvil: se guarda en este móvil y agranda los textos (títulos, preguntas, avisos, campos para
// escribir). Solo los textos: botones, personajes y lienzo de dibujo se quedan como están (ver bigText.css).
const KEY = 'adriagame:letra-grande';
const listeners = new Set();
let current = (() => { try { return localStorage.getItem(KEY) === '1'; } catch { return false; } })();

export function setBigText(on) {
  current = Boolean(on);
  try { localStorage.setItem(KEY, current ? '1' : '0'); } catch { /* sin almacenamiento: dura esta visita */ }
  listeners.forEach(listener => listener());
}
const subscribe = listener => { listeners.add(listener); return () => listeners.delete(listener); };
export const useBigText = () => useSyncExternalStore(subscribe, () => current, () => false);

export function applyBigText(on) {
  const root = document.documentElement;
  if (on) root.dataset.bigText = 'on';
  else delete root.dataset.bigText;
}
