import { useEffect, useRef } from 'react';
import { asset } from './media.js';

export function usePresenter(cue, scene, enabled, setDucked) {
  const duck = useRef(setDucked);
  duck.current = setDucked;
  useEffect(() => {
    if (!cue || !enabled) return;
    const controller = new AbortController();
    const url = asset('voice', scene + '.mp3');
    let voice;
    const release = () => duck.current(false);
    void (async () => {
      try {
        const response = await fetch(url, { method: 'HEAD', signal: controller.signal });
        if (controller.signal.aborted || !response.ok || !response.headers.get('content-type')?.startsWith('audio/')) return;
        voice = new Audio(url);
        voice.addEventListener('playing', () => duck.current(true));
        voice.addEventListener('ended', release);
        voice.addEventListener('error', release);
        await voice.play();
      } catch {
        if (!controller.signal.aborted) release();
      }
    })();
    return () => {
      controller.abort();
      voice?.pause();
      release();
    };
  }, [cue, scene, enabled]);
}
