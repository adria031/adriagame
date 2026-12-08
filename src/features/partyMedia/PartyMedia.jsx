import { useEffect, useState } from 'react';
import inventory from 'virtual:party-media';

const files = new Set(inventory);
const backgrounds = {
  answering: 'fondo_ondas_loop.mp4',
  question: 'fondo_garabatos_loop.mp4',
  option_a: 'fondo_cuadros_loop.mp4',
  option_b: 'fondo_cuadros_loop.mp4',
  voting: 'fondo_lunares_loop.mp4',
  reveal: 'fondo_sunburst_loop.mp4',
  round_result: 'fondo_lunares_loop.mp4',
  finished: 'fondo_sunburst_loop.mp4',
};

export function partyMediaUrl(file) {
  return files.has(file) ? import.meta.env.BASE_URL + 'party-media/' + file.split('/').map(encodeURIComponent).join('/') : undefined;
}

export function PartyImage({ file, className }) {
  const src = partyMediaUrl(file);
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

export function PartyBackground({ phase, warmNext = false }) {
  const allowed = useMotionAllowed();
  const src = partyMediaUrl(backgrounds[phase]);
  const nextPhase = { answering: 'question', question: 'option_a', option_b: 'voting', voting: 'reveal' }[phase];
  const next = partyMediaUrl(backgrounds[nextPhase]);
  return allowed && <>
    {src && <PartyVideo key={src} src={src} />}
    {warmNext && next && <link rel="prefetch" href={next} />}
  </>;
}

function PartyVideo({ src, transition = false }) {
  const [visible, setVisible] = useState(false);
  const [failed, setFailed] = useState(false);
  if (failed) return null;
  return <video className={transition ? 'party-media-transition' : 'party-video-bg'}
    data-playing={visible} src={src} autoPlay muted loop={!transition} playsInline
    preload="auto" aria-hidden="true" onPlaying={() => setVisible(true)}
    onWaiting={() => setVisible(false)} onEnded={() => setFailed(true)} onError={() => setFailed(true)} />;
}

export function PartyTransition({ scene }) {
  const allowed = useMotionAllowed();
  const src = partyMediaUrl('transicion_' + scene + '.webm');
  return allowed && src ? <PartyVideo key={src} src={src} transition /> : null;
}

export function PreloadDuelArt() {
  const transition = partyMediaUrl('transicion_question.webm');
  const images = [
    'vs.png', 'corona_ganadora.png', 'destello_ganadora.png',
    'tarjeta_nube_azul.png', 'tarjeta_nube_rosa.png',
    'tarjeta_nube_azul_perdedora.png', 'tarjeta_nube_rosa_perdedora.png',
  ].map(partyMediaUrl).filter(Boolean);
  return <>
    {images.map(src => <link key={src} rel="preload" as="image" href={src} />)}
    {transition && <link rel="prefetch" href={transition} />}
  </>;
}
