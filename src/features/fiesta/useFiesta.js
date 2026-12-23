import { onRoomPing, phasePinger } from '../../lib/supabase/roomPing.js';
import { useCallback, useEffect, useRef, useState } from 'react';
import { quizRpc } from '../adivinalo/quizSession.js';

export const readFiesta = (client, room) => quizRpc(client, 'fiesta_state', { p_room_id: room });
export const startFiesta = (client, room, kind = 'new') => quizRpc(client, 'fiesta_start', { p_room_id: room, p_kind: kind });

// Milisegundos de servidor transcurridos desde que empezó la fase, proyectados sobre el reloj local.
export function fiestaElapsed(view, now = performance.now()) {
  if (!view) return 0;
  return Math.max(0, Date.parse(view.server_now) - Date.parse(view.phase_started_at) + Math.max(0, now - view.clockAnchor));
}

export function fiestaRemaining(view, now = performance.now()) {
  if (!view?.deadline) return null;
  return Math.max(0, Date.parse(view.deadline) - Date.parse(view.server_now) - Math.max(0, now - view.clockAnchor));
}

// La TV hace avanzar las fases por plazo; el servidor decide si toca.
function shouldTick(view) {
  if (!view || view.paused || view.phase === 'finished') return false;
  if (view.phase === 'playing' || view.phase === 'final_vote') return true;
  return Boolean(view.deadline) && Date.parse(view.deadline) <= Date.parse(view.server_now);
}

export function useFiesta(client, room, host = false, { enabled = true } = {}) {
  const [view, setView] = useState(null);
  const [error, setError] = useState('');
  const [clock, setClock] = useState(() => performance.now());
  const refreshRef = useRef(() => {});
  useEffect(() => {
    setView(null);
    if (!client || !room || !enabled) return;
    let active = true;
    let timeout;
    let running = false;
    const ping = phasePinger('fiesta');
    const clockTimer = setInterval(() => setClock(performance.now()), 100);
    async function poll() {
      if (running) return;
      running = true;
      clearTimeout(timeout);
      let next;
      try {
        const started = performance.now();
        next = await readFiesta(client, room);
        if (host && shouldTick(next)) {
          const advanced = await quizRpc(client, 'fiesta_tick', { p_match: next.id, p_version: next.version });
          if (advanced) next = await readFiesta(client, room);
        }
        if (active) {
          setView(next && { ...next, clockAnchor: (started + performance.now()) / 2 });
          setError('');
        }
        if (host && next) ping(next.id + ':' + next.version);
      } catch (failure) {
        if (active) setError(failure.message);
      } finally {
        running = false;
        // Mientras se juega un minijuego, la Fiesta solo espera a que acabe: basta con preguntar de vez en cuando.
        if (active) timeout = setTimeout(poll, !next ? 4000 : next.phase === 'playing' ? (host ? 1500 : 3000) : 700);
      }
    }
    refreshRef.current = () => { clearTimeout(timeout); void poll(); };
    void poll();
    const off = host ? () => {} : onRoomPing(() => { if (active) void poll(); });
    return () => { active = false; clearTimeout(timeout); clearInterval(clockTimer); off(); };
  }, [client, room, host, enabled]);

  const send = useCallback(async (kind, value = null) => {
    if (!view) throw Error('La Fiesta todavía no está lista.');
    const result = await quizRpc(client, 'fiesta_send', { p_match: view.id, p_version: view.version, p_kind: kind, p_value: value });
    refreshRef.current();
    return result;
  }, [client, view?.id, view?.version]);

  const command = useCallback(async action => {
    if (!view) return false;
    const result = await quizRpc(client, 'fiesta_command', { p_match: view.id, p_version: view.version, p_action: action });
    refreshRef.current();
    return result;
  }, [client, view?.id, view?.version]);

  return {
    view, error, send, command, refresh: () => refreshRef.current(),
    remaining: fiestaRemaining(view, clock), elapsed: fiestaElapsed(view, clock),
  };
}
