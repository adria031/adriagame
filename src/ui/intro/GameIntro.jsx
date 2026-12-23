import { useEffect, useRef, useState } from 'react';
import { GameBackground } from '../components/GameBackground.jsx';
import { PlayerPortrait } from '../components/CharacterPortrait.jsx';
import { asset } from '../adapters/media.js';
import { BigCountdown, COUNTDOWN_MS } from '../stagefx/StageFx.jsx';
import styles from './gameIntro.module.css';

// Cabecera animada de cada juego en la tele: icono, título letra a letra, lema, concursantes y voz del presentador.
export const INTRO_SECONDS = 6.2;
export const INTROS = Object.freeze({
  respondelo: { title: 'Respóndelo', tagline: 'Responde, vota… ¡y que gane la más graciosa!', color: 'var(--pink)' },
  adivinalo: { title: 'Adivínalo', tagline: 'Tres rondas de preguntas a toda velocidad', color: 'var(--yellow)' },
  mentiroso: { title: 'Mentiroso', tagline: 'Inventa mentiras y caza la verdad', color: 'var(--cyan)' },
  dibujalo: { title: 'Dibújalo', tagline: 'Dibuja, inventa títulos y adivina', color: 'var(--orange)' },
});

// countdown: al acabar la cabecera, 3, 2, 1… ¡YA! y entonces empieza el juego (juegos sueltos).
export function GameIntro({ mode, players = [], voice = true, doubled = false, hold = false, motion = true, countdown = false, onDone, onCountdown }) {
  const intro = INTROS[mode];
  const done = useRef(onDone);
  done.current = onDone;
  const counting = useRef(onCountdown);
  counting.current = onCountdown;
  // La voz suena una vez por cabecera (no vuelve a sonar cuando la cabecera pasa a esperar la partida).
  useEffect(() => {
    if (!intro || !voice) return undefined;
    const speak = setTimeout(() => {
      void new Audio(asset('voice', 'intros/intro_' + mode + '.mp3')).play().catch(() => {});
    }, 450);
    return () => clearTimeout(speak);
  }, [mode, voice, intro]);
  const [count, setCount] = useState(null);
  useEffect(() => {
    if (!intro || hold) return undefined;
    if (!countdown) {
      const end = setTimeout(() => done.current?.(), INTRO_SECONDS * 1000);
      return () => clearTimeout(end);
    }
    let frame, told = false;
    const started = performance.now();
    const tick = () => {
      const ms = performance.now() - started - INTRO_SECONDS * 1000;
      // Aviso a los móviles para que hagan el 3, 2, 1 a la vez.
      if (ms >= 0 && !told) { told = true; counting.current?.(ms); }
      if (ms >= COUNTDOWN_MS - 200) { setCount(null); done.current?.(); return; }
      setCount(ms >= 0 ? Math.floor(ms / 100) * 100 : null);
      frame = requestAnimationFrame(tick);
    };
    frame = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(frame);
  }, [hold, intro, countdown]);
  if (!intro) return null;
  const cast = players.slice(0, 10);
  return <div className={styles.intro} role="region" style={{ '--mode': intro.color }} aria-label={'Empieza ' + intro.title}>
    <GameBackground scene="intro" motion={motion} />
    <div className={styles.rays} aria-hidden="true" />
    <div className={styles.center}>
      <img className={styles.icon} src={asset('fiesta', 'icono_' + mode + '.png')} alt="" />
      <h1 className={styles.title}>{[...intro.title].map((letter, index) =>
        <span key={index} style={{ '--i': index }}>{letter}</span>)}</h1>
      <p className={styles.tagline}>{intro.tagline}</p>
      {doubled && <p className={styles.double}>¡Vale doble!</p>}
    </div>
    {cast.length > 0 && <ul className={styles.cast}>{cast.map((player, index) =>
      <li key={player.player_id ?? player.id} style={{ '--i': index }}>
        <PlayerPortrait player={player} size={cast.length > 7 ? 120 : 150} />
      </li>)}</ul>}
    {count !== null && <BigCountdown ms={count} />}
  </div>;
}
