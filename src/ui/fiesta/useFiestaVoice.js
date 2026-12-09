import { useEffect, useRef } from 'react';
import { asset } from '../adapters/media.js';
import { fiestaScript } from '../../features/fiesta/presenter.js';

// Disponibilidad de cada locución: se consulta una vez. Si falta, la Fiesta sigue sin ella.
const available = new Map();
function exists(url) {
  if (!available.has(url)) {
    available.set(url, fetch(url, { method: 'HEAD' })
      .then(response => response.ok && (response.headers.get('content-type') ?? '').startsWith('audio/'))
      .catch(() => false));
  }
  return available.get(url);
}

// Reproduce el guion de la fase en curso en orden, sin solaparse y con la música atenuada.
// Tras una recarga solo suenan las locuciones que aún no habían empezado.
export function useFiestaVoice(view, elapsedMs, enabled, setDucked) {
  const duck = useRef(setDucked);
  duck.current = setDucked;
  const elapsed = useRef(elapsedMs);
  elapsed.current = elapsedMs;
  const key = view ? view.id + ':' + view.version + ':' + view.phase : null;
  const viewRef = useRef(view);
  viewRef.current = view;
  useEffect(() => {
    if (!key || !enabled) return;
    const script = fiestaScript(viewRef.current);
    if (!script.length) return;
    let cancelled = false;
    let current = null;
    const timers = [];
    const queue = [];
    const start = performance.now() - elapsed.current;
    async function next() {
      if (cancelled || current || !queue.length) return;
      const line = queue.shift();
      const url = asset('voice', 'fiesta/' + line + '.mp3');
      if (!(await exists(url)) || cancelled) { void next(); return; }
      const audio = new Audio(url);
      current = audio;
      const done = () => {
        if (current !== audio) return;
        current = null;
        duck.current(false);
        void next();
      };
      audio.addEventListener('playing', () => duck.current(true));
      audio.addEventListener('ended', done);
      audio.addEventListener('error', done);
      audio.play().catch(done);
    }
    for (const entry of script) {
      if (!entry.line) continue;
      const delay = entry.at * 1000 - (performance.now() - start);
      if (delay < -1500) continue;
      timers.push(setTimeout(() => { queue.push(entry.line); void next(); }, Math.max(0, delay)));
    }
    return () => {
      cancelled = true;
      timers.forEach(clearTimeout);
      current?.pause();
      current = null;
      duck.current(false);
    };
  }, [key, enabled]);
}
