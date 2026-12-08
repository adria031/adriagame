import { useRef, useState } from 'react';
import { roomRpc } from '../../lib/supabase/lobby.js';
import { useAnswerClock } from '../answers/useAnswerClock.js';

import { DuelScene } from '../../ui/tv/Scenes.jsx';
import { GameTimer } from '../../ui/components/GameTimer.jsx';
import { VoteScreen } from '../../ui/mobile/Screens.jsx';
import { GameBackground } from '../../ui/components/GameBackground.jsx';
import styles from '../../ui/tv/tv.module.css';

export function HostVotingPanel({ view, disabled, onAction }) {
  const vote = view.voting_demo;
  const seconds = useAnswerClock(view, vote);
  const revealed = vote.status === 'revealed';
  return <section className={styles.game} aria-label="Duelo de prueba">
    <GameBackground scene="duel" /><div className={styles.scrim} />
    {!revealed && <header className={styles.header}>
      <span>Vota desde tu móvil</span><GameTimer remaining={seconds === null ? null : seconds * 1000} />
    </header>}
    <div className={styles.scene}>
      <DuelScene duel={vote} phase={revealed ? 'reveal' : 'voting'} participants={view.participants ?? []} />
    </div>
    {!revealed && <footer className={styles.controls}>
      <button type="button" disabled={disabled || seconds !== 0} onClick={() => onAction('close_vote_demo')}>Revelar resultados</button>
    </footer>}
  </section>;
}

export function PlayerVotingPanel({ view, client }) {
  const vote = view.voting_demo;
  const seconds = useAnswerClock(view, vote);
  const [receipt, setReceipt] = useState(null);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState(null);
  const sending = useRef(false);

  async function cast(option) {
    if (sending.current || !vote.can_vote || seconds === null || seconds === 0 || vote.my_vote || receipt) return;
    sending.current = true;
    setPending(true);
    setError(null);
    try {
      const result = await roomRpc(client, 'cast_vote', { p_duel_id: vote.duel_id, p_choice: option });
      setReceipt(result.choice);
    } catch (failure) {
      setError(failure);
    } finally {
      sending.current = false;
      setPending(false);
    }
  }

  if (vote.status === 'revealed') return <p>Tus puntos en este duelo: <strong>{vote.my_points}</strong></p>;
  if (vote.my_vote || receipt) return <p role="status">Voto confirmado: {vote.my_vote ?? receipt}</p>;
  if (!vote.can_vote) return <p>No puedes votar en tu propio duelo. Mira la televisión.</p>;
  if (error?.code === 'VOTE_ALREADY_CAST') return <p role="status">{error.message}</p>;
  if (seconds === 0 || error?.code === 'VOTE_DEADLINE_PASSED') return <p role="status">Se acabó el tiempo para votar.</p>;
  return <>
    <GameTimer remaining={seconds === null ? null : seconds * 1000} />
    <VoteScreen duel={vote} phase="voting" open={seconds !== null} busy={pending}
      onVote={cast} error={error} player={view.me} />
  </>;
}
