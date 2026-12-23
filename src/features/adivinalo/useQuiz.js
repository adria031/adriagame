import {useEffect,useState,useCallback,useRef} from 'react';
import {readQuiz,tickQuiz,submitQuiz,quizRemaining} from './quizSession.js';
import {onRoomPing,phasePinger} from '../../lib/supabase/roomPing.js';

export function useQuiz(client,roomId,{host=false,enabled=true}={}) {
 const [view,setView]=useState(null);
 const [error,setError]=useState(null);
 const [now,setNow]=useState(()=>performance.now());
 const [sending,setSending]=useState(false);
 const pending=useRef(false);
 useEffect(()=>{
  setView(null);setError(null);
  if(!client||!roomId||!enabled)return;
  let cancelled=false,timer,running=false;
  const ping=phasePinger('adivinalo');
  async function poll(){
   if(running)return;
   running=true;clearTimeout(timer);
   try{
    let next=await readQuiz(client,roomId);
    if(cancelled)return;
    if(host&&next&&next.phase!=='finished'){
     const all=next.phase==='answering'&&next.players.length>0&&next.players.every(p=>p.answered);
     if(all||(next.deadline&&Date.parse(next.deadline)<=Date.parse(next.server_now))){
      await tickQuiz(client,next.id);
      next=await readQuiz(client,roomId);
     }
    }
    if(!cancelled){setView(next?{...next,clockAnchor:performance.now()}:null);setError(null);}
    if(host&&next)ping(next.id+':'+next.phase+':'+next.position);
   }catch(e){if(!cancelled)setError(e.message);}
   finally{running=false;if(!cancelled)timer=setTimeout(poll,host?700:1000);}
  }
  poll();
  const off=host?()=>{}:onRoomPing(()=>{if(!cancelled)void poll();});
  return()=>{cancelled=true;clearTimeout(timer);off();};
 },[client,roomId,host,enabled]);
 useEffect(()=>{
  if(!enabled)return;
  const timer=setInterval(()=>setNow(performance.now()),100);
  return()=>clearInterval(timer);
 },[enabled]);
 const submit=useCallback(async response=>{
  if(pending.current||!view||view.phase!=='answering'||quizRemaining(view)===0)return false;
  pending.current=true;setSending(true);
  try{await submitQuiz(client,view.id,view.position,response);return true;}
  catch(e){setError(e.message);return false;}
  finally{pending.current=false;setSending(false);}
 },[client,view]);
 return {view,error,remaining:quizRemaining(view,now),submit,sending};
}
