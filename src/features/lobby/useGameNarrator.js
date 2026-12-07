import { useCallback, useEffect, useRef, useState } from 'react';
import { narratorLine } from './narratorLines.js';

/**
 * Browser speechSynthesis, no API key or remote speech service.
 * Browsers require a user gesture to allow audio, so the narrator is off
 * until the host presses "Activar narrador".
 */
export function useGameNarrator() {
  const [enabled,setEnabled]=useState(false);
  const [supported,setSupported]=useState(true);
  const [captions,setCaptions]=useState('');
  const activeRef=useRef(false);
  const lastRef=useRef(null);
  const currentRef=useRef(null);

  useEffect(()=>{
    setSupported(typeof window!=='undefined' && 'speechSynthesis' in window && 'SpeechSynthesisUtterance' in window);
    return ()=>{ activeRef.current=false; if(typeof window!=='undefined' && window.speechSynthesis) window.speechSynthesis.cancel(); };
  },[]);

  const speak=useCallback((text)=>{
    if(!activeRef.current || !text || typeof window==='undefined' || !window.speechSynthesis)return;
    const speech=window.speechSynthesis;
    speech.cancel();
    const utterance=new window.SpeechSynthesisUtterance(text);
    utterance.lang='es-ES';
    utterance.rate=1.0;
    utterance.pitch=1.0;
    utterance.volume=.75;
    const voices=speech.getVoices();
    const candidates=voices.filter(voice=>voice.lang.toLowerCase().startsWith('es')); const spanish=candidates.find(v=>/natural|neural|premium|enhanced/i.test(v.name)) ?? candidates.find(v=>v.lang.toLowerCase()==='es-es' && !v.localService) ?? candidates.find(v=>v.lang.toLowerCase()==='es-es') ?? candidates[0];
    if(spanish)utterance.voice=spanish;
    currentRef.current=utterance;
    setCaptions(text);
    speech.speak(utterance);
  },[]);

  const toggle=useCallback(()=>{
    if(activeRef.current){
      activeRef.current=false;
      window.speechSynthesis?.cancel();
      setEnabled(false);
      setCaptions('');
      return;
    }
    if(typeof window==='undefined' || !window.speechSynthesis || !window.SpeechSynthesisUtterance){
      setSupported(false);
      return;
    }
    activeRef.current=true;
    setEnabled(true);
    lastRef.current=null;

  },[speak]);

  const announce=useCallback((key,scene,variation=0)=>{
    if(!['intro','answering','scoreboard','tiebreak','podium'].includes(scene))return;
    if(!key || key===lastRef.current)return;
    lastRef.current=key;
    if(activeRef.current)speak(narratorLine(scene,variation));
  },[speak]);

  return {enabled,supported,captions,toggle,announce};
}
