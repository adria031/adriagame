import { useEffect, useRef } from 'react';
import { endsRoom } from '../../lib/supabase/lobby.js';
import { attachRoomChannel, detachRoomChannel, receiveRoomPing } from '../../lib/supabase/roomPing.js';

// Broadcast invalidates the snapshot. The database remains authoritative
// even when a client misses events or receives them out of order.
export function useRoomSync(connection, { read, heartbeat, interval, onData, onError }) {
  const handlers = useRef(null);
  useEffect(() => {
    handlers.current = { read, heartbeat, onData, onError };
  });

  useEffect(() => {
    if (!connection) return;
    const { client, room } = connection;
    let stopped = false;
    let reading = false;
    let pending = false;
    let beating = false;
    let refreshTimer;
    let heartbeatTimer;
    let confirmTimer;
    let channel;
    // Un fallo suelto (red, base de datos ocupada, un cambio de juego a medias) no debe echar a nadie:
    // solo se da la sala por perdida si se repite tres veces seguidas, comprobando de nuevo a los 2 s.
    let strikes = 0;

    function stop() {
      if (stopped) return;
      stopped = true;
      clearInterval(refreshTimer);
      clearInterval(heartbeatTimer);
      clearTimeout(confirmTimer);
      window.removeEventListener('online', resume);
      document.removeEventListener('visibilitychange', visible);
      if (channel) { detachRoomChannel(channel); void client.removeChannel(channel); }
    }

    function fail(error) {
      if (stopped) return;
      if (endsRoom(error)) {
        strikes += 1;
        if (strikes < 3) {
          clearTimeout(confirmTimer);
          confirmTimer = setTimeout(() => void resume(), 2000);
          return;
        }
      }
      handlers.current.onError(error);
      if (endsRoom(error)) stop();
    }

    async function refresh() {
      if (stopped) return;
      if (reading) {
        pending = true;
        return;
      }
      reading = true;
      do {
        pending = false;
        try {
          const snapshot = await handlers.current.read(client, room.id);
          strikes = 0;
          if (!stopped) handlers.current.onData(snapshot);
        } catch (error) {
          fail(error);
        }
      } while (pending && !stopped);
      reading = false;
    }

    async function beat() {
      if (stopped || beating) return;
      beating = true;
      try {
        await handlers.current.heartbeat(client, room.id);
        strikes = 0;
      } catch (error) {
        fail(error);
      } finally {
        beating = false;
      }
    }

    async function resume() {
      await beat();
      void refresh();
    }

    function visible() {
      if (document.visibilityState === 'visible') void resume();
    }

    channel = client.channel('room:' + room.id, { config: { private: true } })
      .on('broadcast', { event: 'room_changed' }, ({ payload }) => {
        if (payload?.room_id === room.id) void refresh();
      })
      // Avisos de la tele (cambio de fase, cuenta atrás): ver roomPing.js.
      .on('broadcast', { event: 'ping' }, ({ payload }) => receiveRoomPing(payload))
      .subscribe((status) => {
        if (status === 'SUBSCRIBED') { attachRoomChannel(channel); void refresh(); }
      });

    refreshTimer = setInterval(refresh, 15000);
    heartbeatTimer = setInterval(beat, interval);
    window.addEventListener('online', resume);
    document.addEventListener('visibilitychange', visible);
    void refresh();
    return stop;
  }, [connection, interval]);
}
