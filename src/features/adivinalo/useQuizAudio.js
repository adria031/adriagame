import {useEffect,useRef} from 'react';
const voices={1:'ronda_calentamiento',2:'ronda_dedo_rapido',3:'ronda_cuenta_atras'};
export function useQuizAudio(view,remaining){
 const context=useRef(null),last=useRef(''),tick=useRef(''),voice=useRef(null);
 useEffect(()=>{
  function unlock(){try{context.current??=new AudioContext();void context.current.resume();}catch{}}
  window.addEventListener('pointerdown',unlock);
  return()=>{window.removeEventListener('pointerdown',unlock);context.current?.close();context.current=null;voice.current?.pause();};
 },[]);
 function tone(freq,duration=.12){
  const ctx=context.current;if(!ctx||ctx.state!=='running')return;
  const o=ctx.createOscillator(),g=ctx.createGain();o.frequency.value=freq;g.gain.setValueAtTime(.035,ctx.currentTime);g.gain.exponentialRampToValueAtTime(.001,ctx.currentTime+duration);o.connect(g);g.connect(ctx.destination);o.start();o.stop(ctx.currentTime+duration);
 }
 useEffect(()=>{
  if(!view)return;
  const key=view.id+'/'+view.position+'/'+view.phase;if(last.current===key)return;last.current=key;
  let clip;
  if(view.phase==='round_intro')clip=voices[view.round];
  if(view.phase==='question'){tone(520);clip=view.question?.type==='number'?'pregunta_numero':view.question?.type==='order'?'pregunta_ordena':null;}
  if(view.phase==='reveal'){tone(view.players.some(p=>p.correct)?780:220,.25);if(view.players.every(p=>!p.correct))clip='nadie_acierta';else if(view.players.every(p=>p.correct))clip='todos_aciertan';}
  if(view.phase==='round_result')clip='clasificacion';
  if(view.phase==='finished')clip='podio';
  voice.current?.pause();
  if(clip){const audio=new Audio(import.meta.env.BASE_URL+'media/voice/adivinalo/'+clip+'.mp3');voice.current=audio;audio.volume=.8;audio.play().catch(()=>{});}
 },[view]);
 useEffect(()=>{
  if(view?.phase!=='answering'||remaining==null)return;
  const sec=Math.ceil(remaining/1000),key=view.id+'/'+view.position+'/'+sec;
  if(sec>0&&sec<=5&&tick.current!==key){tick.current=key;tone(440+(5-sec)*90,.08);}
 },[view,remaining]);
}
