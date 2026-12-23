// Avisos instantáneos tele → móviles por el canal de la sala (Supabase Realtime, canal privado).
// La tele avisa cuando cambia una fase o empieza la cuenta atrás; los móviles vuelven a leer el estado
// en ese momento en vez de esperar a su siguiente consulta. Es solo un atajo: la base de datos sigue mandando
// y, si un aviso se pierde, la consulta periódica de siempre lo arregla.
const listeners = new Set();
let channel = null;

export function attachRoomChannel(next) { channel = next; }
export function detachRoomChannel(old) { if (channel === old) channel = null; }

export function onRoomPing(listener) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

export function receiveRoomPing(payload) {
  for (const listener of [...listeners]) {
    try { listener(payload ?? {}); } catch { /* un oyente roto no para a los demás */ }
  }
}

export function sendRoomPing(payload) {
  if (!channel) return;
  void channel.send({ type: 'broadcast', event: 'ping', payload }).catch?.(() => {});
}

// Para los bucles de consulta: devuelve una función que la tele llama con cada vista; si cambió la fase
// (o lo que indique «key»), avisa a los móviles.
export function phasePinger(kind) {
  let last = null;
  return key => {
    if (key == null || key === last) return;
    const first = last === null;
    last = key;
    if (!first) sendRoomPing({ kind: 'refresh', game: kind });
  };
}
