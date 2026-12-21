import { useEffect, useRef, useState } from 'react';
import { asset } from '../../ui/adapters/media.js';
import { MUSIC_LOOP } from './musicPlan.js';

// Música original de Adria Game: un tema en bucle por momento del juego (scripts/musica_juego.py).
// Arranca con el primer toque en la tele y cambia de tema con un fundido cruzado.
const LEVEL = .5;
const DUCK = 10 ** (-12 / 20);
const FADE = 1.2;
// Tensión (últimos segundos de una cuenta atrás): el tema se acelera un poco y sube algo de volumen.
const TENSE_RATE = 1.07;
const TENSE_GAIN = 10 ** (2.5 / 20);

export function usePartyMusic() {
  const audio = useRef(null);
  const wanted = useRef('sala');
  const ducked = useRef(false);
  const volumeRef = useRef(.6);
  const tense = useRef(false);
  const [playing, setPlaying] = useState(false);
  const [volume, setVolume] = useState(.6);
  const [unavailable, setUnavailable] = useState(false);

  useEffect(() => () => {
    if (audio.current) {
      void audio.current.context.close();
      audio.current = null;
    }
  }, []);

  function masterLevel() {
    return volumeRef.current * LEVEL * (ducked.current ? DUCK : 1) * (tense.current ? TENSE_GAIN : 1);
  }

  function load(track, name) {
    if (!track.buffers.has(name)) {
      track.buffers.set(name, fetch(asset('music', name + '.mp3'))
        .then(response => { if (!response.ok) throw new Error('music ' + response.status); return response.arrayBuffer(); })
        .then(data => track.context.decodeAudioData(data))
        .catch(() => null));
    }
    return track.buffers.get(name);
  }

  // Pone el tema pedido (o silencio con null), fundiendo el que sonaba.
  async function apply(track) {
    const name = wanted.current;
    if (track.current?.name === name) return;
    const now = track.context.currentTime;
    const old = track.current;
    track.current = null;
    if (old) {
      old.gain.gain.cancelScheduledValues(now);
      old.gain.gain.setValueAtTime(old.gain.gain.value, now);
      old.gain.gain.linearRampToValueAtTime(0, now + FADE);
      try { old.source.stop(now + FADE + .05); } catch { /* ya parada */ }
    }
    if (!name || !MUSIC_LOOP[name]) return;
    const token = {};
    track.pending = token;
    const buffer = await load(track, name);
    if (track.pending !== token || wanted.current !== name || audio.current !== track) return;
    track.pending = null;
    if (!buffer) { setUnavailable(true); return; }
    const source = track.context.createBufferSource();
    source.buffer = buffer;
    source.loop = true;
    source.loopStart = 0;
    source.loopEnd = Math.min(MUSIC_LOOP[name], buffer.duration);
    source.playbackRate.value = tense.current ? TENSE_RATE : 1;
    const gain = track.context.createGain();
    const start = track.context.currentTime;
    gain.gain.setValueAtTime(0, start);
    gain.gain.linearRampToValueAtTime(1, start + (old ? FADE : .4));
    source.connect(gain);
    gain.connect(track.master);
    source.start(start + .02);
    track.current = { name, source, gain };
    setUnavailable(false);
  }

  // Tema del momento: sala, fiesta, respondelo, adivinalo, dibujalo, votacion, podio, o null para callar.
  function setTrack(name) {
    if (wanted.current === name) return;
    wanted.current = name;
    const track = audio.current;
    if (track && track.context.state === 'running') void apply(track);
  }

  function setDucked(next) {
    ducked.current = next;
    const track = audio.current;
    if (!track) return;
    const now = track.context.currentTime;
    const param = track.master.gain;
    param.cancelScheduledValues(now);
    param.setValueAtTime(param.value, now);
    param.linearRampToValueAtTime(masterLevel(), now + .3);
  }

  function setTension(next) {
    if (tense.current === next) return;
    tense.current = next;
    const track = audio.current;
    if (!track) return;
    const now = track.context.currentTime;
    const rate = track.current?.source.playbackRate;
    if (rate) { rate.cancelScheduledValues(now); rate.setValueAtTime(rate.value, now); rate.linearRampToValueAtTime(next ? TENSE_RATE : 1, now + (next ? 1.5 : .6)); }
    const param = track.master.gain;
    param.cancelScheduledValues(now);
    param.setValueAtTime(param.value, now);
    param.linearRampToValueAtTime(masterLevel(), now + (next ? 1.5 : .6));
  }

  function updateVolume(value) {
    volumeRef.current = value;
    setVolume(value);
    const track = audio.current;
    if (track) track.master.gain.setTargetAtTime(masterLevel(), track.context.currentTime, .02);
  }

  async function toggleMusic() {
    try {
      if (!audio.current) {
        const context = new AudioContext();
        const master = context.createGain();
        master.gain.value = masterLevel();
        master.connect(context.destination);
        audio.current = { context, master, buffers: new Map(), current: null, pending: null };
        // Se precargan todos los temas para que los cambios sean inmediatos.
        for (const name of Object.keys(MUSIC_LOOP)) void load(audio.current, name);
      }
      const track = audio.current;
      if (track.context.state === 'running' && playing) {
        await track.context.suspend();
        setPlaying(false);
        return;
      }
      await track.context.resume();
      setPlaying(true);
      await apply(track);
    } catch {
      setUnavailable(true);
      setPlaying(false);
    }
  }

  return { playing, volume, unavailable, toggleMusic, updateVolume, setTrack, setDucked, setTension };
}
