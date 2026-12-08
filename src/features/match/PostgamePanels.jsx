import { PartyBackground } from '../partyMedia/PartyMedia.jsx';
import { useEffect, useRef, useState } from 'react';
import { CheckCircle2, RefreshCw, Trophy, Flag } from 'lucide-react';
import { roomRpc } from '../../lib/supabase/lobby.js';

const OPTIONS = {
  rematch: { title: 'Revancha', description: 'Otra partida con puntos desde cero', icon: RefreshCw },
  championship: { title: 'Campeonato', description: 'Seguir sumando los puntos', icon: Trophy },
  finish: { title: 'Finalizar', description: 'Terminar el concurso', icon: Flag },
};

function readableChoice(choice) { return OPTIONS[choice]?.title ?? choice; }

function Options({ ballot, onVote, disabled }) {
  return <div className="postgame-options" role="group" aria-label="Elige qué hacer después del podio">
    {ballot.options.map(choice => {
      const option = OPTIONS[choice];
      if (!option) return null;
      const Icon = option.icon;
      return <button className="postgame-option" type="button" key={choice}
        onClick={() => onVote(choice)} disabled={disabled || Boolean(ballot.my_vote)}>
        <Icon size={28} aria-hidden="true" />
        <span><strong>{option.title}</strong><small>{option.description}</small></span>
      </button>;
    })}
  </div>;
}

function BallotSummary({ ballot }) {
  if (ballot.status === 'unresolved') return <p role="status">La votación ha quedado pendiente. El anfitrión debe actualizar el concurso.</p>;
  if (ballot.status === 'resolved') return <div className="postgame-winner" role="status">
    <strong>{ballot.resolution_method === 'draw_after_second_tie'
      ? `Dos votaciones empatadas: el sorteo de desempate ha elegido ${readableChoice(ballot.winner)}.`
      : `¡Habéis elegido ${readableChoice(ballot.winner)}!`}</strong>
    <ul>{ballot.options.map(choice => <li key={choice}>{readableChoice(choice)}: {ballot.tally?.[choice] ?? 0} votos</li>)}</ul>
    <p>{ballot.winner === 'finish' ? '¡Gracias por jugar a Adria Game!' : 'Preparando el siguiente concurso…'}</p>
  </div>;
  return <p role="status">{ballot.votes_cast} de {ballot.eligible} votos recibidos.
    {ballot.round === 2 ? ' Segunda votación: solo las opciones empatadas.' : ''}</p>;
}

export function HostPostgamePanel({ view, client, onRefresh, motion }) {
  const ballot = view.postgame;
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const performing = useRef(false);

  async function action(name) {
    if (performing.current) return;
    performing.current = true;
    setBusy(true);
    setError(null);
    try {
      const operation = name === 'open' ? 'postgame_ballot_open'
        : name === 'continue' ? 'postgame_continue' : 'postgame_ballot_advance';
      await roomRpc(client, operation, { p_game_id: view.game.id });
      await onRefresh();
    } catch (failure) {
      setError(failure);
    } finally {
      performing.current = false;
      setBusy(false);
    }
  }

  useEffect(() => {
    if (!ballot?.available || !['open', 'runoff'].includes(ballot.status)) return;
    const timer = setInterval(() => {
      if (ballot.votes_cast >= ballot.eligible || Date.now() >= Date.parse(ballot.deadline)) void action('advance');
    }, 700);
    return () => clearInterval(timer);
  // Actions are serialized by a ref and the database. Refresh rebinds each cycle.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ballot?.available, ballot?.status, ballot?.deadline, ballot?.round, ballot?.votes_cast, ballot?.eligible, view.game.id]);

  useEffect(() => {
    if (ballot?.available) return;
    const timeout = setTimeout(() => void action('open'), 8000);
    return () => clearTimeout(timeout);
  // Only trigger once per game and availability change.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ballot?.available, view.game.id]);

  useEffect(() => {
    if (ballot?.status !== 'resolved' || !['rematch','championship'].includes(ballot.winner)) return;
    const timeout = setTimeout(() => void action('continue'), 6000);
    return () => clearTimeout(timeout);
  // The host calls this once when the server has resolved the family vote.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ballot?.status, ballot?.winner, view.game.id]);

  return <section className="postgame-panel postgame-host" data-status={ballot?.status} aria-label="Decisión después del podio">
    <PartyBackground phase="finished" motion={motion} />
    <h3>¿Seguimos jugando?</h3>
    {!ballot?.available ? <>
      <p>Elegid desde el móvil cómo continúa la fiesta.</p>
      <button type="button" className="button button-primary" disabled={busy}
        onClick={() => void action('open')}>Abrir votación</button>
    </> : <>
      <BallotSummary ballot={ballot} />
      {['open','runoff'].includes(ballot.status) && <><div className="party-next-options" aria-hidden="true">{ballot.options.map(choice=><span key={choice}>{readableChoice(choice)}</span>)}</div><p>Votad desde el móvil</p><button className="button button-secondary" disabled={busy} onClick={() => void action('advance')}>Avanzar</button></>}
      {ballot.status === 'resolved' && ['rematch','championship'].includes(ballot.winner) &&
        <button type="button" className="button button-secondary" disabled={busy}
          onClick={() => void action('continue')}>Continuar partida</button>}
    </>}
    {error && <p className="field-error" role="alert">{error.message ?? 'No se pudo actualizar la votación.'}</p>}
  </section>;
}

export function PlayerPostgamePanel({ view, client, onRefresh }) {
  const ballot = view.postgame;
  const [busy, setBusy] = useState(false);
  const [accepted, setAccepted] = useState(null);
  const [error, setError] = useState(null);
  const submitting = useRef(false);

  useEffect(() => { setAccepted(null); }, [view.game.id, ballot?.round]);

  async function vote(choice) {
    if (submitting.current || ballot?.my_vote || accepted) return;
    submitting.current = true;
    setBusy(true);
    setError(null);
    try {
      await roomRpc(client, 'postgame_ballot_cast', { p_game_id: view.game.id, p_choice: choice });
      setAccepted(choice);
      await onRefresh();
    } catch (failure) {
      setError(failure);
      await onRefresh();
    } finally {
      submitting.current = false;
      setBusy(false);
    }
  }

  return <section className="postgame-panel" aria-label="Tu votación final">
    <h2>¿Qué hacemos ahora?</h2>
    {!ballot?.available ? <p>Preparando la votación final…</p> : <>
      {['open','runoff'].includes(ballot.status) && (ballot.my_vote || accepted
        ? <p className="postgame-receipt" role="status"><CheckCircle2 size={20} aria-hidden="true" /> Voto confirmado: {readableChoice(ballot.my_vote ?? accepted)}. Mira la televisión.</p>
        : <Options ballot={ballot} disabled={busy} onVote={choice => void vote(choice)} />)}
      {busy && <p role="status">Enviando tu voto…</p>}
      <BallotSummary ballot={ballot} />
    </>}
    {error && <p className="field-error" role="alert">{error.message ?? 'No se pudo enviar el voto.'}</p>}
  </section>;
}
