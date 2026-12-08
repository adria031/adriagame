import { useEffect, useRef, useState } from 'react';

// Original instrumental loop. The audio context is created by a user gesture.
const melody = [76,0,79,81,79,76,74,0,77,0,81,84,81,77,76,0,79,0,76,72,74,76,79,0,74,0,77,79,77,74,72,0];
const chords = [[60,64,67,69],[65,69,72,76],[57,60,64,67],[55,59,62,65]];
const bass = [48,53,45,43];
const beat = .245;

export function usePartyMusic() {
  const audio = useRef(null);
  const ducked = useRef(false);
  const mood = useRef('lobby');
  function setScene(scene) { mood.current = scene; }
  const [playing, setPlaying] = useState(false);
  const [volume, setVolume] = useState(.32);
  const [unavailable, setUnavailable] = useState(false);

  useEffect(() => () => {
    if (audio.current) {
      clearInterval(audio.current.timer);
      void audio.current.context.close();
      audio.current = null;
    }
  }, []);

  function setDucked(next) {
    ducked.current = next;
    const track = audio.current;
    if (!track) return;
    const now = track.context.currentTime;
    const param = track.gain.gain;
    param.cancelAndHoldAtTime(now);
    param.linearRampToValueAtTime(volume * .22 * (next ? 10 ** (-12 / 20) : 1), now + .3);
  }

  function updateVolume(value) {
    setVolume(value);
    const track = audio.current;
    if (track) track.gain.gain.setTargetAtTime(value * .22 * (ducked.current ? 10 ** (-12 / 20) : 1), track.context.currentTime, .02);
  }

  async function toggleMusic() {
    try {
      if (!audio.current) {
        const context = new AudioContext();
        const gain = context.createGain();
        gain.gain.value = volume * .22;
        gain.connect(context.destination);
        const track = { context, gain, timer: null, step: 0, next: 0 };
        audio.current = track;
      }
      const track = audio.current;
      if (track.context.state === 'running' && track.timer !== null) {
        clearInterval(track.timer);
        track.timer = null;
        await track.context.suspend();
        setPlaying(false);
        return;
      }
      await track.context.resume();
      if (audio.current !== track || track.timer !== null) return;
      track.next = track.context.currentTime + .04;
      const schedule = () => {
        while (track.next < track.context.currentTime + .12) {
          const scene = mood.current;
          const quiet = scene === 'answering';
          const energetic = ['voting','reveal','podium','scoreboard'].includes(scene);
          const step = track.step % 32;
          const bar = Math.floor(step / 8);
          const note = melody[step];
          if (note && (!quiet || step % 4 === 0)) playNote(track, note, .19, 'triangle', quiet ? .12 : .27);
          if (step % 4 === 0) playNote(track, bass[bar] + (step % 8 === 4 ? 7 : 0), .32, 'sine', .55);
          if (step % 4 === 2) for (const pitch of chords[bar]) playNote(track, pitch, .24, 'sine', .11);
          playNote(track, step % 4 === 0 ? 36 : 90, .045, 'sine', step % 4 === 0 ? .25 : .045);
          if (energetic && step % 4 === 3) playNote(track, chords[bar][2]+12, .10, 'sine', .15);
          track.next += beat * (quiet ? 1.18 : energetic ? .88 : 1);
          track.step += 1;
        }
      };
      schedule();
      track.timer = setInterval(schedule, 55);
      setPlaying(true);
      setUnavailable(false);
    } catch {
      setUnavailable(true);
      setPlaying(false);
    }
  }

  return { playing, volume, unavailable, toggleMusic, updateVolume, setScene, setDucked };
}

function playNote({ context, gain, next }, midi, duration, type, strength) {
  const oscillator = context.createOscillator();
  const envelope = context.createGain();
  oscillator.type = type;
  oscillator.frequency.value = 440 * 2 ** ((midi - 69) / 12);
  envelope.gain.setValueAtTime(.001, next);
  envelope.gain.exponentialRampToValueAtTime(strength, next + .025);
  envelope.gain.exponentialRampToValueAtTime(.001, next + duration);
  oscillator.connect(envelope);
  envelope.connect(gain);
  oscillator.start(next);
  oscillator.stop(next + duration);
}
