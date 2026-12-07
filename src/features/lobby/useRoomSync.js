import { useEffect, useRef } from 'react';
import { endsRoom } from '../../lib/supabase/lobby.js';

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
    let channel;

    function stop() {
      if (stopped) return;
      stopped = true;
      clearInterval(refreshTimer);
      clearInterval(heartbeatTimer);
      window.removeEventListener('online', resume);
      document.removeEventListener('visibilitychange', visible);
      if (channel) void client.removeChannel(channel);
    }

    function fail(error) {
      if (stopped) return;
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
      .subscribe((status) => {
        if (status === 'SUBSCRIBED') void refresh();
      });

    refreshTimer = setInterval(refresh, 15000);
    heartbeatTimer = setInterval(beat, interval);
    window.addEventListener('online', resume);
    document.addEventListener('visibilitychange', visible);
    void refresh();
    return stop;
  }, [connection, interval]);
}
