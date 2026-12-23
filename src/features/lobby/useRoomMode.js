import { useEffect, useState } from 'react';
import { quizRpc } from '../adivinalo/quizSession.js';
import { onRoomPing } from '../../lib/supabase/roomPing.js';

// Qué juego hay en marcha en la sala ({mode, status}). Es una consulta muy ligera: con ella cada pantalla solo
// pregunta por el estado del juego activo, en vez de por los cuatro a la vez (eso saturaba la base de datos).
export function useRoomMode(client, room, interval = 2500) {
  const [mode, setMode] = useState(null);
  useEffect(() => {
    setMode(null);
    if (!client || !room) return;
    let active = true, timeout, running = false;
    async function poll() {
      if (running) return;
      running = true;
      clearTimeout(timeout);
      try {
        const next = await quizRpc(client, 'room_mode', { p_room_id: room });
        if (active) setMode(previous => previous?.mode === next?.mode && previous?.status === next?.status ? previous : next);
      } catch {
        // Un fallo suelto no cambia nada: se vuelve a preguntar en el siguiente turno.
      } finally {
        running = false;
        if (active) timeout = setTimeout(poll, interval);
      }
    }
    void poll();
    const off = onRoomPing(() => { if (active) void poll(); });
    return () => { active = false; clearTimeout(timeout); off(); };
  }, [client, room, interval]);
  return mode;
}

// Qué estados de juego hay que consultar según el modo de la sala. La Fiesta se consulta siempre que hay partida:
// durante sus minijuegos la sala cambia al modo del minijuego (y una pantalla recargada a mitad no sabría que hay
// Fiesta debajo). useFiesta pregunta despacio cuando no hay Fiesta o mientras se juega un minijuego.
export function useActiveGames(client, room) {
  const roomMode = useRoomMode(client, room);
  const mode = roomMode?.mode;
  const live = ['playing', 'finished'].includes(roomMode?.status);
  return {
    known: Boolean(roomMode),
    fiesta: live,
    adivinalo: live && mode === 'adivinalo',
    dibujalo: live && mode === 'dibujalo',
    mentiroso: live && mode === 'mentiroso',
  };
}
