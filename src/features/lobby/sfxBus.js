// Canal de efectos grabados de la tele (tic-tac, bocina).
// Solo la tele registra un reproductor (useShowEffects, tras pulsar «Efectos»);
// en los móviles nadie lo registra y playSfx no hace nada.
let player = null;
const last = new Map();

export const SFX_FILES = Object.freeze({ tic: '/media/sfx/tic.mp3', bocina: '/media/sfx/bocina.mp3' });

export function setSfxPlayer(next) { player = next; }

// Evita que dos marcadores en pantalla a la vez suenen dos veces el mismo segundo.
export function playSfx(name, key = name) {
  if (!player) return;
  const now = Date.now();
  if (now - (last.get(key) ?? 0) < 700) return;
  last.set(key, now);
  player(name);
}
