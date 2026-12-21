import { useEffect, useRef } from 'react';

// Aviso de «te toca» en el móvil, una vez por cada clave nueva:
// · vibración (Android; el iPhone no deja vibrar a las webs),
// · un «ding» corto (si el móvil no está en silencio) y
// · un destello amarillo en la pantalla con un pequeño rebote, que se ve siempre.
let context;
function unlock() {
  try {
    context ??= new (window.AudioContext || window.webkitAudioContext)();
    if (context.state !== 'running') void context.resume();
    // El iPhone solo «abre» el audio si suena algo dentro del toque: un instante en silencio basta.
    const silent = context.createBuffer(1, 1, 22050), source = context.createBufferSource();
    source.buffer = silent; source.connect(context.destination); source.start();
  } catch { /* sin audio */ }
}

function ding() {
  if (!context || context.state !== 'running') return;
  const now = context.currentTime;
  [[880, 0], [1318.5, .11]].forEach(([frequency, delay]) => {
    const oscillator = context.createOscillator(), gain = context.createGain();
    oscillator.type = 'sine';
    oscillator.frequency.value = frequency;
    gain.gain.setValueAtTime(.0001, now + delay);
    gain.gain.exponentialRampToValueAtTime(.18, now + delay + .015);
    gain.gain.exponentialRampToValueAtTime(.0001, now + delay + .32);
    oscillator.connect(gain); gain.connect(context.destination);
    oscillator.start(now + delay); oscillator.stop(now + delay + .35);
  });
}

function flash() {
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const layer = document.createElement('div');
  layer.setAttribute('aria-hidden', 'true');
  Object.assign(layer.style, { position: 'fixed', inset: '0', zIndex: '50', pointerEvents: 'none',
    background: 'radial-gradient(circle, rgba(255,210,63,.15) 30%, rgba(255,210,63,.75) 100%)', opacity: '0' });
  document.body.append(layer);
  const animation = layer.animate([{ opacity: 0 }, { opacity: 1, offset: .25 }, { opacity: 0 }],
    { duration: reduced ? 500 : 750, iterations: reduced ? 1 : 2 });
  animation.onfinish = () => layer.remove();
  setTimeout(() => layer.remove(), 2000);
  if (!reduced) document.querySelector('main')?.animate(
    [{ transform: 'scale(1)' }, { transform: 'scale(1.03)' }, { transform: 'scale(.99)' }, { transform: 'scale(1)' }],
    { duration: 450, easing: 'ease-out' });
}

export function useTurnBuzz(key) {
  const last = useRef(null);
  useEffect(() => {
    window.addEventListener('pointerdown', unlock);
    window.addEventListener('keydown', unlock);
    return () => { window.removeEventListener('pointerdown', unlock); window.removeEventListener('keydown', unlock); };
  }, []);
  useEffect(() => {
    if (!key || key === last.current) return;
    last.current = key;
    try { navigator.vibrate?.([70, 50, 70]); } catch { /* sin vibración */ }
    ding();
    flash();
  }, [key]);
}
