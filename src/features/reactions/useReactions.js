import { useEffect, useRef, useState } from 'react';
import { quizRpc } from '../adivinalo/quizSession.js';

export const REACTIONS = Object.freeze([
  { kind: 'risa', label: 'Me parto' },
  { kind: 'corazon', label: 'Me encanta' },
  { kind: 'fuego', label: '¡Fuego!' },
  { kind: 'tomate', label: '¡Tomatazo!' },
]);
export const REACTION_SECONDS = 3.4;

// Tele: pregunta cada segundo por las reacciones nuevas mientras hay partida y las deja flotar unos segundos.
export function useReactionFeed(client, room, enabled) {
  const [items, setItems] = useState([]);
  const after = useRef(null);
  useEffect(() => {
    after.current = null;
    setItems([]);
    if (!client || !room || !enabled) return;
    let active = true, timeout;
    async function poll() {
      try {
        const data = await quizRpc(client, 'reactions_since', { p_room_id: room, p_after: after.current });
        if (!active) return;
        if (after.current !== null && data?.items?.length) {
          const born = performance.now();
          setItems(list => [...list.filter(item => born - item.born < REACTION_SECONDS * 1000),
            ...data.items.map(item => ({ ...item, born }))].slice(-30));
        }
        after.current = data?.last ?? after.current;
      } catch {
        // Si falla una consulta, se vuelve a preguntar en la siguiente.
      } finally {
        if (active) timeout = setTimeout(poll, 1000);
      }
    }
    void poll();
    return () => { active = false; clearTimeout(timeout); };
  }, [client, room, enabled]);
  useEffect(() => {
    if (!items.length) return;
    const timer = setTimeout(() => setItems(list => list.filter(item => performance.now() - item.born < REACTION_SECONDS * 1000)), 1000);
    return () => clearTimeout(timer);
  }, [items]);
  return items;
}

// Móvil: manda una reacción (como mucho una cada 0,35 s desde este móvil; el servidor pone su propio límite).
export function useSendReaction(client, room) {
  const last = useRef(0);
  return kind => {
    const now = performance.now();
    if (!client || !room || now - last.current < 350) return false;
    last.current = now;
    navigator.vibrate?.(12);
    void quizRpc(client, 'react', { p_room_id: room, p_kind: kind }).catch(() => {});
    return true;
  };
}
