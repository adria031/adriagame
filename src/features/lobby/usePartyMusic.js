import { useEffect, useRef, useState } from 'react';

// Original instrumental loop. The audio context is created by a user gesture.
const melody = [72, 76, 79, 76, 74, 77, 81, 77, 76, 79, 84, 79, 74, 77, 81, 79];
const bass = [48, 50, 45, 43];
const beat = .27;

export function usePartyMusic() {
  const audio = useRef(null);
  const [playing, setPlaying] = useState(false);
  const [volume, setVolume] = useState(.45);
  const [unavailable, setUnavailable] = useState(false);

  useEffect(() => () => {
    if (audio.current) {
      clearInterval(audio.current.timer);
      void audio.current.context.close();
      audio.current = null;
    }
  }, []);

  function updateVolume(value) {
    setVolume(value);
    const track = audio.current;
    if (track) track.gain.gain.setTargetAtTime(value * .22, track.context.currentTime, .02);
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
          playNote(track, melody[track.step % 16], .13, 'triangle', .52);
          if (track.step % 4 === 0) playNote(track, bass[Math.floor(track.step / 4) % 4], .37, 'sine', .7);
          track.next += beat;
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

  return { playing, volume, unavailable, toggleMusic, updateVolume };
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
