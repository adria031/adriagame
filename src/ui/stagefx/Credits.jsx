import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { GameBackground } from '../components/GameBackground.jsx';
import { PlayerPortrait } from '../components/CharacterPortrait.jsx';
import { nightHighlights } from '../../features/recap/recap.js';
import styles from './credits.module.css';

const SPEED = 95; // px por segundo

// Créditos finales de la noche, como en una película: protagonistas, premios, mejores frases y despedida.
export function Credits({ players = [], awards = [], champion, motion = true, onDone }) {
  const roll = useRef(null);
  const [duration, setDuration] = useState(null);
  const done = useRef(onDone);
  done.current = onDone;
  const night = useRef(nightHighlights()).current;
  const byId = id => players.find(player => (player.player_id ?? player.id) === id);
  const byName = name => players.find(player => player.display_name === name);
  useLayoutEffect(() => {
    const height = roll.current?.offsetHeight ?? 2000;
    setDuration((height + 1080) / SPEED);
  }, []);
  useEffect(() => {
    if (!duration) return undefined;
    const timer = setTimeout(() => done.current?.(), duration * 1000 + 600);
    return () => clearTimeout(timer);
  }, [duration]);
  const brain = night.brain ? byId(night.brain[0]) : null;
  return <section className={styles.credits} aria-label="Créditos finales">
    <GameBackground scene="podium" motion={motion} />
    <div className={styles.veil} aria-hidden="true" />
    <div ref={roll} className={styles.roll} style={duration ? { '--duration': duration + 's' } : { visibility: 'hidden' }}>
      <p className={styles.small}>Una producción de</p>
      <h1>Adria Game</h1>
      <p className={styles.lead}>Una noche de juegos en familia</p>

      <h2>Protagonistas</h2>
      <ul className={styles.cast}>{players.map(player => <li key={player.player_id ?? player.id}>
        <PlayerPortrait player={player} size={150} /></li>)}</ul>

      {champion && <><h2>Campeón de la noche</h2>
        <div className={styles.champion}><PlayerPortrait player={champion} size={230} /></div></>}

      {awards.length > 0 && <><h2>Premios</h2>
        <dl className={styles.roles}>{awards.map(award => <div key={award.title}>
          <dt>{award.title}</dt><dd>{award.names.join(' y ')}</dd></div>)}</dl></>}

      {night.answers.length > 0 && <><h2>Las mejores frases</h2>
        {night.answers.map(item => <figure key={item.text} className={styles.quote}>
          {item.question && <figcaption>{item.question}</figcaption>}
          <blockquote>«{item.text}»</blockquote>
          <p>— {byName(item.name)?.display_name ?? item.name ?? 'Anónimo'} · {item.votes} {item.votes === 1 ? 'voto' : 'votos'}</p>
        </figure>)}</>}

      {night.lie && <><h2>La mentira de la noche</h2>
        <figure className={styles.quote}>
          <figcaption>{night.lie.prompt}</figcaption>
          <blockquote>«{night.lie.text}»</blockquote>
          <p>— {night.lie.authors.map(id => byId(id)?.display_name).filter(Boolean).join(' y ') || 'Anónimo'} · engañó a {night.lie.fooled}</p>
        </figure></>}

      {brain && <><h2>El cerebrito</h2><p className={styles.role}>{brain.display_name} · {night.brain[1]} aciertos</p></>}

      <h2>Equipo técnico</h2>
      <dl className={styles.roles}>
        <div><dt>Presentador</dt><dd>La voz de Adria Game</dd></div>
        <div><dt>Luces, música y confeti</dt><dd>La tele del salón</dd></div>
        <div><dt>Mandos</dt><dd>{players.length} móviles con poca batería</dd></div>
        <div><dt>Catering</dt><dd>Turrón y polvorones</dd></div>
      </dl>
      <p className={styles.small}>Ningún jugador resultó herido durante la grabación (salvo en su orgullo).</p>

      <h1 className={styles.end}>Fin</h1>
      <p className={styles.lead}>¡Felices fiestas!</p>
    </div>
    <button type="button" className={styles.skip} onClick={() => done.current?.()}>Cerrar créditos</button>
  </section>;
}
