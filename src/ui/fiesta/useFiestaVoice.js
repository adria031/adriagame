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
    // La voz de la cuenta atrás va dentro del propio vídeo.
    if (viewRef.current.phase === 'countdown') return;
    const script = fiestaScript(viewRef.current);
    if (!script.length) return;
    let cancelled = false;
    let current = null;
    let loading = false;
    const storageKey = "fiesta-voice:" + key;
    let played = new Set();
    try { played = new Set(JSON.parse(sessionStorage.getItem(storageKey) ?? "[]")); } catch { /* optional storage */ }
    const timers = [];
    const queue = [];
    const start = performance.now() - elapsed.current;
    async function next() {
      if (cancelled || loading || current || !queue.length) return;
      loading = true;
      const {line, index} = queue.shift();
      const url = asset('voice', 'fiesta/' + line + '.mp3');
      const found = await exists(url);
      loading = false;
      if (!found || cancelled) {
        if (!cancelled && !queue.length) duck.current(false);
        void next();
        return;
      }
      const audio = new Audio(url);
      current = audio;
      const done = () => {
        if (current !== audio) return;
        current = null;
        if (!queue.length) duck.current(false);
        void next();
      };
      audio.addEventListener('playing', () => {
        if (cancelled || current !== audio) return;
        played.add(index);
        try { sessionStorage.setItem(storageKey, JSON.stringify([...played])); } catch { /* optional storage */ }
        duck.current(true);
      });
      audio.addEventListener('ended', done);
      audio.addEventListener('error', done);
      audio.play().catch(done);
    }
    for (const [index, entry] of script.entries()) {
      if (!entry.line || played.has(index)) continue;
      const delay = entry.at * 1000 - (performance.now() - start);
      if (delay < -1500) continue;
      timers.push(setTimeout(() => { queue.push({line: entry.line, index}); void next(); }, Math.max(0, delay)));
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
