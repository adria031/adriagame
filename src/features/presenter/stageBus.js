// Efectos de plató en la tele (luces, foco al protagonista): los juegos avisan y la capa de efectos los pinta.
// Solo efectos visuales: nunca cambian el estado ni los tiempos de la partida.
const listeners = new Set();

export function onStage(listener) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

export function emitStage(event) {
  listeners.forEach(listener => { try { listener(event); } catch { /* un efecto nunca rompe el juego */ } });
}

// Qué luz acompaña a cada pullita del presentador.
export const QUIP_LIGHT = Object.freeze({
  unanime: 'gold', dibujo_arrasa: 'gold', mentira_cuela: 'gold', todos_aciertan: 'gold', racha: 'gold', lider: 'gold',
  sin_votos: 'red', gana_casa: 'red', nadie_verdad: 'red', nadie_acierta: 'red', dibujo_vacio: 'red',
});
