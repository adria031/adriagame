import { useEffect, useState } from 'react';
import { asset, SCENE_BACKGROUNDS } from '../adapters/media.js';
import styles from './media.module.css';

export function useReducedMotion() {
  const [reduced, setReduced] = useState(false);
  useEffect(() => {
    const media = window.matchMedia('(prefers-reduced-motion: reduce)');
    const update = () => setReduced(media.matches);
    update();
    media.addEventListener('change', update);
    return () => media.removeEventListener('change', update);
  }, []);
  return reduced;
}

export function GameBackground({ scene, motion = true }) {
  const name = SCENE_BACKGROUNDS[scene] ?? SCENE_BACKGROUNDS.lobby;
  const [layers, setLayers] = useState(() => ({ active: 0, names: [name, null] }));
  const reduced = useReducedMotion() || !motion;
  useEffect(() => {
    setLayers(current => {
      if (current.names[current.active] === name) return current;
      if (current.names[1 - current.active] === name) return { ...current, active: 1 - current.active };
      const names = [...current.names];
      names[1 - current.active] = name;
      return { ...current, names };
    });
  }, [name]);
  const poster = asset('bg/posters', name + '.jpg');
  return <div className={styles.background} aria-hidden="true">
    <img className={styles.full} src={poster} alt="" />
    {!reduced && layers.names.map((file, index) => <video key={index} className={styles.full}
      data-on={layers.active === index} src={file ? asset('bg', file + '.mp4') : undefined}
      poster={file ? asset('bg/posters', file + '.jpg') : undefined}
      muted playsInline loop autoPlay preload="auto"
      onPlaying={event => {
        if (file !== name || event.currentTarget.readyState < 3) return;
        setLayers(current => current.active === index ? current : { ...current, active: index });
      }} />)}
  </div>;
}
