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
    utterance.rate=1.07;
    utterance.pitch=1.08;
    utterance.volume=.9;
    const voices=speech.getVoices();
    const spanish=voices.find(voice=>voice.lang.toLowerCase().startsWith('es'));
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
    speak('¡Hola! Soy la voz del juego. Me han quitado el cuerpo para ahorrar presupuesto.');
  },[speak]);

  const announce=useCallback((key,scene,variation=0)=>{
    if(!key || key===lastRef.current)return;
    lastRef.current=key;
    if(activeRef.current)speak(narratorLine(scene,variation));
  },[speak]);

  return {enabled,supported,captions,toggle,announce};
}
