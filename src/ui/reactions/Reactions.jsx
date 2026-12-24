import { useEffect, useState } from 'react';
import { PlayerPortrait } from '../components/CharacterPortrait.jsx';
import { REACTIONS, REACTION_SECONDS, useReactionFeed, useSendReaction } from '../../features/reactions/useReactions.js';
import styles from './reactions.module.css';

const icon = kind => '/media/reacciones/' + kind + '.svg';
// Posición «aleatoria» pero fija para cada reacción (no salta al volver a pintar).
const spread = id => { const x = Math.sin(Number(id) * 12.9898) * 43758.5453; return x - Math.floor(x); };

// Tele: las reacciones suben flotando desde abajo con el personaje de quien la manda.
export function ReactionLayer({ client, room, enabled }) {
  const items = useReactionFeed(client, room, enabled);
  if (!items.length) return null;
  return <div className={styles.layer} aria-hidden="true">
    {items.map(item => <span key={item.id} className={styles.float}
      style={{ left: `${6 + spread(item.id) * 84}%`, '--sway': `${(spread(item.id * 7) - .5) * 120}px`,
        '--tilt': `${(spread(item.id * 3) - .5) * 30}deg`, animationDuration: `${REACTION_SECONDS}s`, animationDelay: `${item.delay ?? 0}ms` }}>
      <img src={icon(item.kind)} alt="" />
      <span className={styles.who}><PlayerPortrait player={{ ...item, display_name: '' }} size={34} /></span>
    </span>)}
  </div>;
}

// Móvil: barra de reacciones abajo, mientras se enseñan respuestas y dibujos.
export function ReactionBar({ client, room }) {
  const send = useSendReaction(client, room);
  const [pressed, setPressed] = useState(null);
  useEffect(() => {
    document.body.dataset.reactions = 'on';
    return () => { delete document.body.dataset.reactions; };
  }, []);
  return <nav className={styles.bar} aria-label="Reacciones">
    {REACTIONS.map(({ kind, label }) => <button key={kind} type="button" aria-label={label}
      data-pressed={pressed === kind || undefined}
      onClick={() => { if (send(kind)) { setPressed(kind); setTimeout(() => setPressed(null), 300); } }}>
      <img src={icon(kind)} alt="" />
    </button>)}
  </nav>;
}
