// Canal de efectos grabados de la tele (tic-tac, bocina).
// Solo la tele registra un reproductor (useShowEffects, tras pulsar «Efectos»);
// en los móviles nadie lo registra y playSfx no hace nada.
let player = null;
const last = new Map();

export const SFX_FILES = Object.freeze({ tic: '/media/sfx/tic.mp3', bocina: '/media/sfx/bocina.mp3' });

export function setSfxPlayer(next) { player = next; }

// Música de tensión: mientras algún marcador de la tele esté en sus últimos 10 segundos.
let tensionHandler = null;
const tense = new Set();
const tensionListeners = new Set();
export function setTensionHandler(next) { tensionHandler = next; next?.(tense.size > 0); }
// Otros que quieren saberlo (las luces de plató).
export function onTension(listener) { tensionListeners.add(listener); listener(tense.size > 0); return () => tensionListeners.delete(listener); }
export function setTimerTension(id, on) {
  const before = tense.size > 0;
  if (on) tense.add(id); else tense.delete(id);
  const after = tense.size > 0;
  if (before !== after) { tensionHandler?.(after); tensionListeners.forEach(listener => listener(after)); }
}

// Evita que dos marcadores en pantalla a la vez suenen dos veces el mismo segundo.
export function playSfx(name, key = name) {
  if (!player) return;
  const now = Date.now();
  if (now - (last.get(key) ?? 0) < 700) return;
  last.set(key, now);
  player(name);
}
