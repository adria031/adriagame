import {useCallback,useEffect,useState} from 'react';
import {onRoomPing,phasePinger} from '../../lib/supabase/roomPing.js';
import {quizRpc,quizRemaining} from '../adivinalo/quizSession.js';

export const readLie = (client,room) => quizRpc(client,'lie_state',{p_room_id:room});

// Mensajes claros para los errores que puede devolver el servidor al enviar.
const MESSAGES={LIE_IS_TRUTH:'¡Eso es la verdad! Inventa otra mentira.',LIE_INVALID_TEXT:'Escribe entre 1 y 40 caracteres.',
  LIE_VOTE_NOT_OPEN:'Espera: aún se están leyendo las respuestas.',LIE_OWN_VOTE:'No puedes votar tu propia mentira.',
  LIE_ALREADY_VOTED:'Ya has votado.',LIE_OWN_QUESTION:'Esta pregunta es tuya: no votas.',LIE_OUTSIDE_WINDOW:'Se acabó el tiempo.'};
export const lieMessage=failure=>{
  const code=Object.keys(MESSAGES).find(key=>String(failure?.message??failure).includes(key));
  return code?MESSAGES[code]:String(failure?.message??failure);
};

export function useLie(client, room, host = false, { enabled = true } = {}) {
  const [view,setView] = useState(null);
  const [error,setError] = useState('');
  const [clock,setClock] = useState(() => performance.now());
  useEffect(()=>{
    setView(null);
    if (!client || !room || !enabled) return;
    let active=true, timeout, running=false;
    const ping=phasePinger('mentiroso');
    const clockTimer=setInterval(()=>setClock(performance.now()),200);
    async function poll() {
      if (running) return;
      running=true; clearTimeout(timeout);
      let next;
      try {
        next=await readLie(client,room);
        if (!active) return;
        // La tele hace avanzar la partida: al acabar el tiempo o cuando todos han escrito o votado.
        if (host && next?.deadline && (Date.parse(next.deadline)<=Date.parse(next.server_now)
          // En la votación, los autores de la pregunta no votan.
          || (['write','vote'].includes(next.phase) && next.players.every(player=>player.sent||player.author)))) {
          const advanced=await quizRpc(client,'lie_tick',{p_match:next.id,p_version:next.version});
          if (advanced) next=await readLie(client,room);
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

  const send=useCallback(async (kind,value)=>{
    if (!view) throw Error('La partida todavía no está lista.');
    return quizRpc(client,'lie_send',{p_match:view.id,p_version:view.version,p_kind:kind,p_value:value});
  },[client,view?.id,view?.version]);
  return {view,remaining:quizRemaining(view,clock),send,error};
}
