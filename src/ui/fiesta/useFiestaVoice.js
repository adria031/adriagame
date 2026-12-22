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

// Un solo canal para el presentador: una frase nunca se corta a medias porque la fase cambie
// (por ejemplo, si alguien suelta la bola o todos votan antes de tiempo). Lo que estaba en cola de la fase
// anterior se descarta, pero la frase que suena termina y la siguiente espera a que acabe.
const channel = { current: null, onIdle: new Set(), listener: null };
function whenIdle() {
  return channel.current ? new Promise(resolve => channel.onIdle.add(resolve)) : Promise.resolve();
}
function finish(audio) {
  if (channel.current !== audio) return;
  channel.current = null;
  channel.listener?.(null);
  const waiting = [...channel.onIdle];
  channel.onIdle.clear();
  waiting.forEach(resolve => resolve());
}
export function stopFiestaVoice() {
  const audio = channel.current;
  audio?.pause();
  finish(audio);
}

// Reproduce el guion de la fase en curso en orden, sin solaparse y con la música atenuada.
// Tras una recarga solo suenan las locuciones que aún no habían empezado.
export function useFiestaVoice(view, elapsedMs, enabled, setDucked, onLine) {
  const duck = useRef(setDucked);
  duck.current = setDucked;
  const announce = useRef(onLine);
  announce.current = onLine;
  const elapsed = useRef(elapsedMs);
  elapsed.current = elapsedMs;
  // La clave es la fase y cuándo empezó (no la versión): la versión sube con cada voto o acción, y antes eso
  // hacía que el guion de la fase volviera a sonar desde el principio.
  const key = view ? view.id + ':' + view.phase + ':' + (view.phase_started_at ?? view.version) : null;
  const viewRef = useRef(view);
  viewRef.current = view;
  // Si la Fiesta desaparece de la tele (se sale o se cierra), el presentador se calla del todo.
  useEffect(() => {
    channel.listener = line => announce.current?.(line);
    return () => { stopFiestaVoice(); channel.listener = null; };
  }, []);
  useEffect(() => { if (!key) stopFiestaVoice(); }, [key]);
  useEffect(() => {
    if (!key || !enabled) return;
    // La voz de la cuenta atrás va dentro del propio vídeo.
    if (viewRef.current.phase === 'countdown') return;
    const script = fiestaScript(viewRef.current);
    if (!script.length) return;
    let cancelled = false;
    let busy = false;
    const storageKey = 'fiesta-voice:' + key;
    let played = new Set();
    try { played = new Set(JSON.parse(sessionStorage.getItem(storageKey) ?? '[]')); } catch { /* optional storage */ }
    const timers = [];
    const queue = [];
    const start = performance.now() - elapsed.current;
    async function next() {
      if (cancelled || busy || !queue.length) return;
      busy = true;
      await whenIdle();
      const { line, index } = queue.shift() ?? {};
      const url = line && asset('voice', 'fiesta/' + line + '.mp3');
      const found = url && !cancelled && await exists(url);
      if (!found || cancelled) {
        busy = false;
        if (!cancelled && !queue.length && !channel.current) duck.current(false);
        void next();
        return;
      }
      const audio = new Audio(url);
      channel.current = audio;
      const done = () => {
        finish(audio);
        if (!channel.current && (cancelled || !queue.length)) duck.current(false);
        busy = false;
        void next();
      };
      audio.addEventListener('playing', () => {
        if (channel.current === audio) channel.listener?.(line);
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
      timers.push(setTimeout(() => { queue.push({ line: entry.line, index }); void next(); }, Math.max(0, delay)));
    }
    return () => {
      // La frase que suena termina; lo pendiente de esta fase se descarta.
      cancelled = true;
      timers.forEach(clearTimeout);
      queue.length = 0;
    };
  }, [key, enabled]);
}
