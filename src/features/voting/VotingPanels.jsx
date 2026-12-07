import { useRef, useState } from 'react';
import { roomRpc } from '../../lib/supabase/lobby.js';
import { useAnswerClock } from '../answers/useAnswerClock.js';
import './voting.css';

function resultTitle({ outcome, winner }) {
  if (outcome === 'winner') return `Gana la respuesta ${winner}`;
  if (outcome === 'forfeit') return `Gana ${winner} por incomparecencia`;
  if (outcome === 'tie') return 'Empate';
  if (outcome === 'no_answers') return 'Duelo sin respuestas';
  return 'Duelo sin votos';
}

export function HostVotingPanel({ view, disabled, onAction }) {
  const vote = view.voting_demo;
  const seconds = useAnswerClock(view, vote);
  const revealed = vote.status === 'revealed';

  return (
    <section className="host-answer-panel answer-review voting-panel" tabIndex={0} aria-labelledby="voting-title">
      <header className="voting-header">
        <h2 id="voting-title">{revealed ? resultTitle(vote) : 'Vota desde tu móvil'}</h2>
        {!revealed && seconds !== null && <span className="answer-clock" role="timer" aria-label="Tiempo de votación">{seconds} s</span>}
        {!revealed && <button className="button button-primary" type="button" disabled={disabled || seconds !== 0}
          onClick={() => onAction('close_vote_demo')}>Revelar resultados</button>}
      </header>
      <p>{vote.question}</p>
      <ul className="vote-options">
        {vote.options.map((option) => (
          <li key={option.option}>
            <strong>Respuesta {option.option}{revealed ? ' · ' + option.author_name : ''}</strong>
            <p>{option.text ?? 'Sin respuesta'}</p>
            {revealed && <p>{option.votes} {option.votes === 1 ? 'voto' : 'votos'}
              {!option.is_house && ` · ${option.points} puntos`}</p>}
          </li>
        ))}
      </ul>
    </section>
  );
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

  if (vote.status === 'revealed') return <div className="player-voting">
    <h2>{resultTitle(vote)}</h2>
    <p>Tus puntos en este duelo: <strong>{vote.my_points}</strong></p>
  </div>;
  if (vote.my_vote || receipt) return <p className="answer-confirmed" role="status">Voto confirmado: {vote.my_vote ?? receipt}</p>;
  if (!vote.can_vote) return <p>No puedes votar en tu propio duelo. Mira la televisión.</p>;
  if (error?.code === 'VOTE_ALREADY_CAST') return <p role="status">{error.message}</p>;
  if (seconds === 0 || error?.code === 'VOTE_DEADLINE_PASSED') return <p role="status">Se acabó el tiempo para votar.</p>;

  return (
    <section className="player-voting" aria-labelledby="vote-heading">
      <h2 id="vote-heading">Elige una respuesta</h2>
      <p>{vote.question}</p>
      {seconds !== null && <p className="answer-clock" role="timer" aria-label="Tiempo de votación">{seconds} s</p>}
      <div className="vote-options">
        {vote.options.map((option) => (
          <button type="button" className="button button-primary vote-option" key={option.option}
            disabled={pending || seconds === null} onClick={() => void cast(option.option)}>
            <strong>Votar {option.option}</strong>
            <span>{option.text}</span>
          </button>
        ))}
      </div>
      {error && <p className="field-error" role="alert">{error.message}</p>}
    </section>
  );
}
