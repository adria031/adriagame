import {useEffect,useRef} from 'react';
let context;
export function unlockQuizAudio(){
 try{context??=new AudioContext();void context.resume();}catch{}
}
function tone(freq,duration=.12,delay=0,volume=.035){
 if(!context||context.state!=='running')return;
 const t=context.currentTime+delay,o=context.createOscillator(),g=context.createGain();
 o.frequency.value=freq;g.gain.setValueAtTime(volume,t);g.gain.exponentialRampToValueAtTime(.001,t+duration);
 o.connect(g);g.connect(context.destination);o.start(t);o.stop(t+duration);
}
// El presentador explica cada ronda al empezarla (public/media/voice/adivinalo/ronda_1..3.mp3). Si falta el audio, no suena nada.
function useRoundVoice(view){
 const key=view?.phase==='round_intro'?view.id+'/'+view.round:null,round=view?.round;
 useEffect(()=>{
  if(!key)return;
  const voice=new Audio('/media/voice/adivinalo/ronda_'+round+'.mp3');
  const timer=setTimeout(()=>{void voice.play().catch(()=>{});},400);
  return()=>{clearTimeout(timer);voice.pause();};
 },[key,round]);
}
export function useQuizAudio(view,remaining){
 useRoundVoice(view);
 const last=useRef(''),tick=useRef(''),answered=useRef(0);
 useEffect(()=>{window.addEventListener('pointerdown',unlockQuizAudio);return()=>window.removeEventListener('pointerdown',unlockQuizAudio);},[]);
 useEffect(()=>{
  if(!view)return;
  const key=view.id+'/'+view.position+'/'+view.phase;
  const count=view.players.filter(p=>p.answered).length;
  if(last.current===key){if(view.phase==='answering'&&count>answered.current)tone(660,.08);answered.current=count;return;}
  last.current=key;answered.current=count;
  if(view.phase==='round_intro'||view.phase==='round_result'||view.phase==='finished'){
   [392,494,587,784].forEach((f,i)=>tone(f,.22,i*.12));
  }
  if(view.phase==='question')tone(520);
  if(view.phase==='reveal'){
   const correct=view.players.some(p=>p.correct);
   (correct?[523,659,784]:[330,220]).forEach((f,i)=>tone(f,.18,i*.13));
   if(view.players.some(p=>p.correct&&p.streak>=3))tone(1047,.22,.45);
  }
 },[view]);
 useEffect(()=>{
  if(view?.phase!=='answering'||remaining==null)return;
  const sec=Math.ceil(remaining/1000),key=view.id+'/'+view.position+'/'+sec;
  if(sec>0&&sec<=5&&tick.current!==key){tick.current=key;tone(440+(5-sec)*90,.08);}
 },[view,remaining]);
}
