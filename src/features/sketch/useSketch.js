import {useCallback,useEffect,useState} from 'react';
import {onRoomPing,phasePinger} from '../../lib/supabase/roomPing.js';
import {quizRpc,quizRemaining} from '../adivinalo/quizSession.js';

// Dibújalo (duelos 1 contra 1): estado, avance de la tele y envíos del móvil.
export const readSketch = (client,room) => quizRpc(client,'sketch_state',{p_room_id:room});

const MESSAGES={SKETCH_OWN_DUEL:'Es tu duelo: tú no votas.',SKETCH_ALREADY_VOTED:'Ya has votado.',
  SKETCH_OUTSIDE_WINDOW:'Se acabó el tiempo.',SKETCH_ALREADY_SENT:'Ese dibujo ya está entregado.',
  SKETCH_INVALID_DRAWING:'No se pudo guardar el dibujo. Prueba otra vez.'};
export const sketchMessage=failure=>{
  const code=Object.keys(MESSAGES).find(key=>String(failure?.message??failure).includes(key));
  return code?MESSAGES[code]:String(failure?.message??failure);
};

export function useSketch(client, room, host = false, { enabled = true } = {}) {
  const [view,setView] = useState(null);
  const [error,setError] = useState('');
  const [clock,setClock] = useState(() => performance.now());
  useEffect(()=>{
    setView(null);
    if (!client || !room || !enabled) return;
    let active=true, timeout, running=false;
    const ping=phasePinger('dibujalo');
    const clockTimer=setInterval(()=>setClock(performance.now()),200);
    async function poll() {
      if (running) return;
      running=true; clearTimeout(timeout);
      let next;
      try {
        next=await readSketch(client,room);
        if (!active) return;
        // La tele hace avanzar la partida: al acabar el tiempo o cuando todos han dibujado o votado.
        if (host && next?.deadline && (Date.parse(next.deadline)<=Date.parse(next.server_now)
          || (['draw','vote'].includes(next.phase) && next.players.every(player=>player.sent||player.author)))) {
          const advanced=await quizRpc(client,'sketch_tick',{p_match:next.id,p_version:next.version});
          if (advanced) next=await readSketch(client,room);
        }
        if (active) {setView(next && {...next,clockAnchor:performance.now()}); setError('');}
        if (host && next) ping(next.id+':'+next.version);
      } catch (failure) {
        if (active) setError(failure.message);
      } finally {
        running=false;
        if (active) timeout=setTimeout(poll,!next?1400:host?700:1000);
      }
    }
    void poll();
    const off=host?()=>{}:onRoomPing(()=>{ if (active) void poll(); });
    return ()=>{active=false;clearTimeout(timeout);clearInterval(clockTimer);off();};
  },[client,room,host,enabled]);

  const send=useCallback(async (kind,value,revision=1)=>{
    if (!view) throw Error('La partida todavía no está lista.');
    return quizRpc(client,'sketch_send',{p_match:view.id,p_version:view.version,p_kind:kind,p_value:value,p_revision:revision});
  },[client,view?.id,view?.version]);
  return {view,remaining:quizRemaining(view,clock),send,error};
}
