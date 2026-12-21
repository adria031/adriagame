import { useCallback, useEffect, useRef, useState } from 'react';
import { soundForStage } from './showSoundPlan.js';
import { SFX_FILES, setSfxPlayer } from './sfxBus.js';

/**
 * Audio is created and resumed ONLY from an explicit host button gesture.
 * Effects never begin by themselves and do not play on participant mobiles.
 */
export function useShowEffects() {
  const [enabled, setEnabled] = useState(false);
  const [volume, setVolume] = useState(.45);
  const [unavailable, setUnavailable] = useState(false);
  const source = useRef(null);
  const heard = useRef(null);
  const enabledRef = useRef(false);
  const volumeRef = useRef(.45);

  useEffect(() => () => {
    const current = source.current;
    source.current = null;
    setSfxPlayer(null);
    if (current) void current.context.close();
  }, []);

  // Efectos grabados (tic-tac, bocina): se cargan al activar los efectos y suenan por el mismo volumen.
  useEffect(() => {
    if (!enabled || !source.current) { setSfxPlayer(null); return undefined; }
    const device = source.current;
    if (!device.samples) {
      device.samples = {};
      for (const [name, url] of Object.entries(SFX_FILES)) {
        fetch(url).then(response => response.arrayBuffer()).then(data => device.context.decodeAudioData(data))
          .then(buffer => { device.samples[name] = buffer; }, () => {});
      }
    }
    setSfxPlayer(name => {
      const buffer = device.samples[name];
      if (!buffer || !enabledRef.current || device.context.state !== 'running') return;
      const node = device.context.createBufferSource();
      const gain = device.context.createGain();
      gain.gain.value = volumeRef.current * (name === 'bocina' ? .55 : .7);
      node.buffer = buffer;
      node.connect(gain);
      gain.connect(device.context.destination);
      node.onended = () => { node.disconnect(); gain.disconnect(); };
      node.start();
    });
    return () => setSfxPlayer(null);
  }, [enabled]);

  const setEffectsVolume = useCallback((next) => {
    const safe = Math.max(0, Math.min(1, Number(next) || 0));
    volumeRef.current = safe;
    setVolume(safe);
    if (source.current) {
      source.current.master.gain.setTargetAtTime(safe * .13, source.current.context.currentTime, .02);
    }
  }, []);

  const toggleEffects = useCallback(async () => {
    if (enabledRef.current) {
      enabledRef.current = false;
      setEnabled(false);
      return;
    }
    try {
      if (!source.current) {
        const AudioContextConstructor = window.AudioContext || window.webkitAudioContext;
        if (!AudioContextConstructor) throw new Error('Audio no disponible');
        const context = new AudioContextConstructor();
        const master = context.createGain();
        master.gain.value = volumeRef.current * .13;
        master.connect(context.destination);
        source.current = { context, master };
      }
      await source.current.context.resume();
      if (source.current.context.state !== 'running') throw new Error('Audio bloqueado');
      enabledRef.current = true;
      setEnabled(true);
      setUnavailable(false);
    } catch {
      enabledRef.current = false;
      setEnabled(false);
      setUnavailable(true);
    }
  }, []);

  const cue = useCallback((scene) => {
    const notes = soundForStage(scene);
    const device = source.current;
    if (!device || !enabledRef.current || !notes || device.context.state !== 'running') return;
    const { context, master } = device;
    const start = context.currentTime + .025;
    for (const note of notes) {
      const oscillator = context.createOscillator();
      const envelope = context.createGain();
      oscillator.type = scene === 'tiebreak' ? 'triangle' : 'sine';
      oscillator.frequency.setValueAtTime(note.hz, start + note.at);
      const onset = start + note.at;
      envelope.gain.setValueAtTime(.0001, onset);
      envelope.gain.exponentialRampToValueAtTime(.5, onset + .015);
      envelope.gain.exponentialRampToValueAtTime(.0001, onset + note.for);
      oscillator.connect(envelope);
      envelope.connect(master);
      oscillator.start(onset);
      oscillator.stop(onset + note.for + .01);
      oscillator.onended = () => {
        oscillator.disconnect();
        envelope.disconnect();
      };
    }
  }, []);

  const cueOnChange = useCallback((key, scene) => {
    if (!key || key === heard.current) return;
    heard.current = key;
    cue(scene);
  }, [cue]);

  return { enabled, volume, unavailable, toggleEffects, setEffectsVolume, cueOnChange };
}
