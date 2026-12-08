import { useEffect, useState } from 'react';
import inventory from 'virtual:party-media';

const files = new Set(inventory);
const backgrounds = {
  lobby: 'sala_espera_loop_v2.mp4',
  answering: 'fondo_ondas_loop.mp4',
  question: 'fondo_garabatos_loop.mp4',
  option_a: 'fondo_cuadros_loop.mp4',
  option_b: 'fondo_cuadros_loop.mp4',
  voting: 'fondo_lunares_loop.mp4',
  reveal: 'fondo_sunburst_loop.mp4',
  round_result: 'fondo_lunares_loop.mp4',
  finished: 'fondo_sunburst_loop.mp4',
};

const transitions = {
  start: 'transicion_cortina.webm',
  question: 'transicion_franjas.webm',
  round_result: 'transicion_burbujas.webm',
  finished: 'transicion_iris.webm',
};

export function partyMediaUrl(file) {
  return files.has(file) ? import.meta.env.BASE_URL + 'party-media/' + file.split('/').map(encodeURIComponent).join('/') : undefined;
}

export function PartyImage({ file, fallback, className }) {
  const src = partyMediaUrl(file) ?? partyMediaUrl(fallback);
  const [unavailable, setUnavailable] = useState(null);
  return src && unavailable !== src
    ? <img className={className} alt="" aria-hidden="true" src={src} onError={() => setUnavailable(src)} />
    : null;
}

function useMotionAllowed() {
  const [allowed, setAllowed] = useState(false);
  useEffect(() => {
    const preference = window.matchMedia('(prefers-reduced-motion: reduce)');
    const update = () => setAllowed(!preference.matches);
    update();
    preference.addEventListener('change', update);
    return () => preference.removeEventListener('change', update);
  }, []);
  return allowed;
}

export function PartyBackground({ phase, warmNext = false, motion = true }) {
  const allowed = useMotionAllowed();
  const src = partyMediaUrl(backgrounds[phase]);
  const nextPhase = { lobby: 'answering', answering: 'question', question: 'option_a', option_b: 'voting', voting: 'reveal', round_result: 'finished' }[phase];
  const next = partyMediaUrl(backgrounds[nextPhase]);
  return allowed && motion && <>
    {src && <PartyVideo key={src} src={src} />}
    {warmNext && next && <link rel="prefetch" href={next} />}
  </>;
}

function PartyVideo({ src, transition = false }) {
  const [visible, setVisible] = useState(false);
  const [failed, setFailed] = useState(false);
  useEffect(() => {
    if (!transition || failed) return;
    // Keep a slow decoder from carrying a decorative wipe into the next phase.
    const timeout = window.setTimeout(() => setFailed(true), 2500);
    return () => window.clearTimeout(timeout);
  }, [transition, failed]);
  if (failed) return null;
  return <video className={transition ? 'party-media-transition' : 'party-video-bg'}
    data-playing={visible} src={src} autoPlay muted loop={!transition} playsInline
    preload="auto" aria-hidden="true" onPlaying={() => setVisible(true)}
    onWaiting={() => setVisible(false)} onEnded={() => setFailed(true)} onError={() => setFailed(true)} />;
}

export function PartyTransition({ scene, motion = true }) {
  const allowed = useMotionAllowed();
  const src = partyMediaUrl(transitions[scene]);
  return allowed && motion && src ? <PartyVideo key={src} src={src} transition /> : null;
}

export function PreloadDuelArt() {
  const clips = Object.values(transitions).map(partyMediaUrl).filter(Boolean);
  const images = [
    'vs.png', 'corona_ganadora.png', 'destello_ganadora.png',
    'tarjeta_nube_azul.png', 'tarjeta_nube_rosa.png',
    'tarjeta_nube_azul_perdedora.png', 'tarjeta_nube_rosa_perdedora.png',
    'tarjeta_bocadillo_azul.png', 'tarjeta_bocadillo_rosa.png',
    'tarjeta_bocadillo_azul_perdedora.png', 'tarjeta_bocadillo_rosa_perdedora.png',
  ].map(partyMediaUrl).filter(Boolean);
  return <>
    {images.map(src => <link key={src} rel="preload" as="image" href={src} />)}
    {clips.map(src => <link key={src} rel="prefetch" href={src} />)}
  </>;
}
