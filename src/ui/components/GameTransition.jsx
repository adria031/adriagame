import { useEffect, useRef, useState } from 'react';
import { asset, TRANSITIONS } from '../adapters/media.js';
import styles from './media.module.css';

export function PreloadTransitions() {
  return Object.values(TRANSITIONS).map(name => <link key={name} rel="prefetch" href={asset('transitions', name + '.webm')} />);
}

export function GameTransition({ scene, onCovered, onDone }) {
  const video = useRef(null);
  const callbacks = useRef({ onCovered, onDone });
  callbacks.current = { onCovered, onDone };
  const covered = useRef(false);
  const cover = () => {
    if (covered.current) return;
    covered.current = true;
    callbacks.current.onCovered();
  };
  const [fallback, setFallback] = useState(() => {
    const ua = navigator.userAgent;
    return /Safari/.test(ua) && !/Chrome|Chromium|Android/.test(ua) ||
      !document.createElement('video').canPlayType('video/webm; codecs="vp9"');
  });
  const [playing, setPlaying] = useState(false);
  useEffect(() => {
    const midpoint = window.setTimeout(cover, fallback ? 220 : 1350);
    const end = window.setTimeout(() => {
      cover();
      callbacks.current.onDone();
    }, fallback ? 450 : 2700);
    return () => { window.clearTimeout(midpoint); window.clearTimeout(end); };
  }, [fallback]);
  useEffect(() => {
    const element = video.current;
    if (fallback || !element?.requestVideoFrameCallback) return;
    let id;
    function frame(_, metadata) {
      if (metadata.mediaTime >= .9) cover();
      else id = element.requestVideoFrameCallback(frame);
    }
    id = element.requestVideoFrameCallback(frame);
    return () => element.cancelVideoFrameCallback(id);
  }, [fallback]);
  return fallback ? <div className={styles.wipe} aria-hidden="true" />
    : <video ref={video} className={styles.transition} data-on={playing} aria-hidden="true"
      src={asset('transitions', TRANSITIONS[scene] + '.webm')} autoPlay muted playsInline preload="auto"
      onPlaying={() => setPlaying(true)} onError={() => setFallback(true)}
      onTimeUpdate={event => { if (event.currentTarget.currentTime >= .9) cover(); }}
      onEnded={() => { cover(); callbacks.current.onDone(); }} />;
}
