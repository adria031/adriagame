import {useCallback,useEffect,useState} from 'react';
import {quizRpc,quizRemaining} from '../adivinalo/quizSession.js';

export const readDraw = (client,room) => quizRpc(client,'draw_state',{p_room_id:room});

export function useDraw(client, room, host = false, { enabled = true } = {}) {
  const [view,setView] = useState(null);
  const [error,setError] = useState('');
  const [clock,setClock] = useState(() => performance.now());
  useEffect(()=>{
    setView(null);
    if (!client || !room || !enabled) return;
    let active=true, timeout;
    const clockTimer=setInterval(()=>setClock(performance.now()),200);
    async function poll() {
      let next;
      try {
        next=await readDraw(client,room);
        if (!active) return;
        if (host && next?.deadline && (Date.parse(next.deadline)<=Date.parse(next.server_now)
          || next.phase==='vote' || (['phrase','drawing','description','titles'].includes(next.phase)
          && next.players.every(player=>player.confirmed)))) {
          const advanced=await quizRpc(client,'draw_tick',{p_match:next.id,p_version:next.version});
          if (advanced) next=await readDraw(client,room);
        }
        if (active) setView(next && {...next,clockAnchor:performance.now()});
      } catch (failure) {
        if (active) setError(failure.message);
      } finally {
        if (active) timeout=setTimeout(poll,!next?1400:host?700:1000);
      }
    }
    void poll();
    return ()=>{active=false;clearTimeout(timeout);clearInterval(clockTimer);};
  },[client,room,host,enabled]);

  const send=useCallback(async (kind,value,revision=1)=>{
    if (!view) throw Error('La partida todavía no está lista.');
    setError('');
    return quizRpc(client,'draw_send',{p_match:view.id,p_version:view.version,p_kind:kind,p_value:value,p_revision:revision});
  },[client,view?.id,view?.version]);
  return {view,remaining:quizRemaining(view,clock),send,error};
}
