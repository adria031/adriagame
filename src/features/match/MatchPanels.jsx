import { useEffect, useRef, useState } from 'react';
import { Flag, MicVocal, Trophy } from 'lucide-react';
import { AVATARS, Avatar } from '../lobby/avatars.jsx';
import { matchHostControl, matchRemaining, matchSubmit } from './matchSession.js';
import './match.css';

const outcomes = {
  winner: 'Duelo decidido por votación',
  tie: 'Empate',
  forfeit: 'Victoria por incomparecencia',
  no_answers: 'Sin respuestas',
  no_votes: 'Sin votos',
};
const introductions = new Set(['question', 'option_a', 'option_b']);
const phaseTitle = {
  question: 'El duelo',
  option_a: 'El duelo',
  option_b: 'El duelo',
  answering: 'Tiempo de respuestas',
  voting: 'Votación abierta',
  reveal: 'El veredicto',
  round_result: 'Clasificación de la ronda',
  finished: 'Podio final',
};

function useMatchClock(view) {
  const [, tick] = useState(0);
  const deadline = view.game.phase_deadline;
  useEffect(() => {
    if (!deadline) return;
    const interval = setInterval(() => tick(value => value + 1), 200);
    return () => clearInterval(interval);
  }, [deadline]);
  return matchRemaining(view, performance.now());
}

export function StartingLights({ lit }) {
  return <div className="match-lights" role="status" aria-label="Preparando la salida">
    {Array.from({ length: 5 }, (_, index) => <i key={index} data-lit={index < lit} aria-hidden="true" />)}
  </div>;
}

function MatchClock({ remaining, paused }) {
  if (remaining === null) return null;
  return <div className="match-clock">
    {paused && <strong role="status">En pausa</strong>}
    <span role="timer" aria-label="Tiempo restante">{Math.ceil(remaining / 1000)} s</span>
  </div>;
}

function Leaderboard({ ranking, final, me }) {
  return <>
    {final && !me && <div className="match-podium" aria-label="Podio">
      {[2, 1, 3].map(rank => {
        const players = ranking.filter(row => row.rank === rank);
        return players.length > 0 && <section key={rank} data-rank={rank} aria-label={`Puesto ${rank}`}>
          <Trophy aria-hidden="true" size={22} />
          <strong>{rank}.º</strong>
          <p>{players.map(row => row.display_name).join(' · ')}</p>
          <span>{players[0].points.toLocaleString('es')} puntos</span>
        </section>;
      })}
    </div>}
    <ol className="match-ranking" aria-label="Clasificación completa">
      {ranking.map((row, index) => {
        const avatar = AVATARS.find(item => item.id === row.avatar_id) ?? AVATARS[0];
        return <li key={row.player_id} data-me={row.player_id === me} style={{ '--rank-delay': `${Math.min(index, 9) * 35}ms` }}>
          <strong>{row.rank}.º</strong>
          <span className="match-avatar"><Avatar avatar={avatar} /></span>
          <span>{row.display_name}{row.player_id === me && ' (tú)'}</span>
          <b>{row.points.toLocaleString('es')} pts</b>
        </li>;
      })}
    </ol>
  </>;
}

function Duel({ duel, revealed, sequential, renderOption }) {
  return <article className="match-duel" data-sequential={sequential || undefined}>
    <h3>{duel.question}</h3>
    <div className="match-options">
      {duel.options.map(option => <div key={option.option} data-option={option.option}
        data-winner={revealed && duel.winner === option.option}>
        <strong>{option.option}</strong>
        {option.lines?.length
          ? <ol className="match-remates">{option.lines.map((line, index) => <li key={index}>{line}</li>)}</ol>
          : <p>{option.text ?? 'Sin respuesta'}</p>}
        {revealed && <>
          <b>{option.author_name}</b>
          <p>{option.votes} {option.votes === 1 ? 'voto' : 'votos'}{!option.is_house && ` · ${option.points} pts`}</p>
          {duel.winner === option.option && <b>Ganó el duelo</b>}
        </>}
        {renderOption?.(option)}
      </div>)}
    </div>
    {revealed && <p className="match-outcome">{outcomes[duel.outcome]}</p>}
  </article>;
}

export function HostMatchPanel({ view, disabled, lights, onAction }) {
  const { match, game } = view;
  const remaining = useMatchClock(view);
  const control = matchHostControl(view, remaining);
  const intro = introductions.has(match.phase);
  const autoAdvance = control === 'advance' && (remaining === 0 ||
    (match.phase === 'voting' && match.all_voted) ||
    (match.phase === 'answering' && match.all_answered));
  const sceneKey = match.sequential ? match.duels[0].duel_id : `${game.round_number}/${match.phase}/${match.step}`;
  const actions = useRef(onAction);
  useEffect(() => { actions.current = onAction; }, [onAction]);

  useEffect(() => {
    if (!autoAdvance || disabled || lights) return;
    // Allow for network jitter. A rejected or lost response triggers a fresh
    // snapshot before the next attempt, using the server's current version.
    const timeout = setTimeout(() => void actions.current('advance', game), 700);
    return () => clearTimeout(timeout);
  }, [autoAdvance, disabled, lights, game.id, game.phase_version]);

  const final = match.phase === 'finished';
  const nextRound = match.phase === 'round_result' && game.round_number < 3;
  const label = control === 'resume' ? 'Reanudar' : control === 'pause' ? 'Pausar'
    : nextRound ? 'Lanzar siguiente ronda' : match.phase === 'round_result' ? 'Mostrar podio' : 'Continuar';

  return <section className="match-board" data-phase={match.phase} aria-label="Partida completa">
    <header className="match-header">
      <div><h2>{phaseTitle[match.phase]}</h2>
        {match.contest && game.round_number === 3 && <p>Final · Tres remates · Puntuación ×3</p>}
        {match.duels && <p>Tanda {match.step}</p>}
      </div>
      {(!intro || match.paused) && <MatchClock remaining={remaining} paused={match.paused} />}
    </header>
    {lights > 0 ? <StartingLights lit={lights} /> :
      <div key={sceneKey} className="match-scene">
        {match.progress && <div className="match-progress">
          <progress aria-label="Respuestas recibidas" value={match.progress.submitted} max={Math.max(1, match.progress.expected)} />
          <p>{match.progress.submitted} de {match.progress.expected} respuestas</p>
        </div>}
        {match.duels && <div className="match-duels" data-sequential={match.sequential || undefined}>
          {match.duels.map(duel => <Duel key={duel.duel_id} duel={duel} sequential={match.sequential} revealed={match.phase === 'reveal'} />)}
        </div>}
        {match.ranking && <Leaderboard ranking={match.ranking} final={final} />}
      </div>}
    {control && <button className="button button-primary" type="button" disabled={disabled || lights > 0}
      onClick={() => void onAction(control, game)}>{label}</button>}
    {nextRound && <p className="match-presenter"><MicVocal size={18} aria-hidden="true" /> Bruno · Preparad la salida</p>}
    {final && <p className="match-presenter"><Flag size={18} aria-hidden="true" /> Vega · La meta es vuestra</p>}
  </section>;
}

function AnswerForm({ question, open, onRefresh, client }) {
  const count = question.lines_required ?? 1;
  const [drafts, setDrafts] = useState(() => Array(count).fill(''));
  const entry = useSubmission(client, question.duel_id, 'answer', onRefresh);
  if (question.submitted || entry.accepted) return <p role="status">Respuesta confirmada.</p>;
  const trimmed = drafts.map(draft => draft.trim());
  const ready = open && !entry.busy && trimmed.every(Boolean);
  return <form className="match-answer" onSubmit={event => {
    event.preventDefault();
    if (ready) void entry.send(count === 3 ? JSON.stringify(trimmed) : trimmed[0]);
  }}>
    {count === 3 && <h3>{question.question}</h3>}
    {drafts.map((draft, index) => <div className="match-remate-field" key={index}>
      <label htmlFor={`match-answer-${index}`}>{count === 3 ? `Remate ${index + 1}` : question.question}</label>
      <textarea id={`match-answer-${index}`} value={draft} maxLength={200} rows={count === 3 ? 2 : 4}
        disabled={!open || entry.busy}
        onChange={event => setDrafts(previous => previous.map((value, i) => i === index ? event.target.value : value))} />
      <small>{draft.length}/200</small>
    </div>)}
    <button className="button button-primary" disabled={!ready}>
      {count === 3 ? 'Confirmar los tres remates' : 'Confirmar respuesta'}
    </button>
    {entry.error && <p className="field-error" role="status">{entry.error.message}</p>}
  </form>;
}

function useSubmission(client, duelId, kind, onRefresh) {
  const [busy, setBusy] = useState(false);
  const [accepted, setAccepted] = useState(null);
  const [error, setError] = useState(null);
  const sending = useRef(false);

  async function send(value) {
    if (sending.current || accepted !== null) return;
    sending.current = true;
    setBusy(true);
    setError(null);
    try {
      await matchSubmit(client, duelId, kind, value);
      setAccepted(value);
    } catch (failure) {
      setError(failure);
    } finally {
      try {
        await onRefresh();
      } finally {
        sending.current = false;
        setBusy(false);
      }
    }
  }
  return { busy, accepted, error, send };
}

function Ballot({ duel, open, client, onRefresh, sequential, phase = 'voting' }) {
  const entry = useSubmission(client, duel.duel_id, 'vote', onRefresh);
  const vote = duel.my_vote ?? entry.accepted;
  return <div>
    <Duel duel={duel} sequential={sequential} revealed={phase === 'reveal'}
      renderOption={option => phase === 'voting' && !vote && duel.can_vote &&
      <button type="button" className="button button-secondary" disabled={!open || entry.busy}
        onClick={() => void entry.send(option.option)}>Votar {option.option}</button>} />
    {vote && <p role="status">Voto {vote} confirmado.</p>}
    {sequential && phase === 'voting' && !duel.can_vote && !vote && <p>En este duelo te toca mirar.</p>}
    {entry.error && <p className="field-error" role="status">{entry.error.message}</p>}
  </div>;
}

export function PlayerMatchPanel({ view, client, onRefresh }) {
  const { match } = view;
  const remaining = useMatchClock(view);
  const open = !match.paused && remaining > 0;
  const intro = introductions.has(match.phase);
  return <div className="match-mobile" data-phase={match.phase}>
    <h2>{phaseTitle[match.phase]}</h2>
    {match.contest && view.game.round_number === 3 && <p className="match-final-caption">Final · Tres remates</p>}
    {(!intro || match.paused) && <MatchClock remaining={remaining} paused={match.paused} />}
    {match.phase === 'answering' && (match.my_question
      ? <AnswerForm key={match.my_question.duel_id} question={match.my_question} open={open} client={client} onRefresh={onRefresh} />
      : <p>Descansas en esta ventana. Mira el plató.</p>)}
    {match.sequential && match.duels.map(duel => <Ballot key={duel.duel_id} duel={duel}
      open={open} client={client} onRefresh={onRefresh} sequential phase={match.phase} />)}
    {!match.sequential && match.phase === 'voting' && (match.duels.length
      ? match.duels.map(duel => <Ballot key={duel.duel_id} duel={duel} open={open} client={client} onRefresh={onRefresh} />)
      : <p>En esta tanda no tienes duelos que votar.</p>)}
    {!match.sequential && match.phase === 'reveal' && match.duels.map(duel => <Duel key={duel.duel_id} duel={duel} revealed />)}
    {match.ranking && <Leaderboard ranking={match.ranking} final={match.phase === 'finished'} me={view.me.player_id} />}
  </div>;
}
