import { PartyImage } from '../partyMedia/PartyMedia.jsx';
import { useEffect, useRef, useState } from 'react';
import { CheckCircle2, Trophy } from 'lucide-react';
import { roomRpc } from '../../lib/supabase/lobby.js';

const tieTitle = { answering: 'Pregunta extra', voting: 'Votación del desempate',
  reveal: '¡Tenemos veredicto!', resolved: 'Podio decidido' };
const tieReason = {
  votes: 'Decidido por la votación de los demás participantes.',
  no_electors: 'Sin electores disponibles: desempate automático.',
  no_answers: 'Sin respuestas tras varios intentos: desempate automático.',
  draw_after_retries: 'Tras varios empates, se ha aplicado el sorteo de desempate.',
};

function TiedNames({ players }) {
  return <div className="podium-tie-names">
    {(players ?? []).map(player => <strong key={player.player_id}>{player.display_name}</strong>)}
  </div>;
}

function TieAnswers({ options, showResults = false }) {
  return <div className="show-options podium-tie-answers">
    {(options ?? []).map((option, i) => <article className="show-option" key={option.token}>
      <div className="response-copy">
        <PartyImage className="party-card-art" file={`tarjeta_nube_${i % 2 ? 'azul' : 'rosa'}.png`} />
        <span className="option-letter" aria-hidden="true">{i + 1}</span>
        <p className="option-text">{option.text}</p>
      </div>
      {showResults && <p className="option-result">{option.author_name} · {option.votes} votos</p>}
    </article>)}
  </div>;
}

export function HostPodiumTiePanel({ view, client, onRefresh }) {
  const tie = view.podium;
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const inFlight = useRef(false);

  async function action(operation) {
    if (inFlight.current) return;
    inFlight.current = true;
    setBusy(true);
    setError(null);
    try {
      await roomRpc(client, operation === 'open' ? 'podium_tie_open' : 'podium_tie_advance', {
        p_game_id: view.game.id,
      });
      await onRefresh();
    } catch (failure) {
      setError(failure);
    } finally {
      inFlight.current = false;
      setBusy(false);
    }
  }

  useEffect(() => {
    if (!tie?.required || tie.available) return;
    const timeout = setTimeout(() => void action('open'), 1200);
    return () => clearTimeout(timeout);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tie?.required, tie?.available, view.game.id]);

  useEffect(() => {
    if (!tie?.available || tie.phase === 'resolved') return;
    // The host drives timed transitions; the server controls all eligibility and results.
    const interval = setInterval(() => void action('advance'), 2500);
    return () => clearInterval(interval);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tie?.available, tie?.phase, tie?.turn, view.game.id]);

  return <section className="match-board show-board podium-tie-panel" aria-live="polite">
    <div className="show-phase">
      <h2><Trophy size={22} aria-hidden="true" /> ¡Desempate del podio!</h2>
      <p>Los puntos no cambian. Solo decidimos el orden de los puestos.</p>
    </div>
    {!tie?.available ? <p>Preparando la pregunta extra…</p> : <>
      <h3>{tieTitle[tie.phase]}</h3>
      <p>Se decide el puesto {tie.rank}.º · Intento {tie.attempt}</p>
      <TiedNames players={tie.contenders} />
      {tie.question && <h3 className="podium-tie-question">{tie.question}</h3>}
      {tie.phase === 'answering' && <p role="status">{tie.received} de {tie.expected} respuestas confirmadas.</p>}
      {tie.phase === 'voting' && <>
        <TieAnswers options={tie.options} />
        <p role="status">{tie.received} de {tie.expected} votos confirmados. Los autores siguen ocultos.</p>
      </>}
      {tie.phase === 'reveal' && <>
        <TieAnswers options={tie.options} showResults />
        <p role="status">¡Gana {tie.winner_name}!</p>
        <p>{tieReason[tie.resolution] ?? ''}</p>
      </>}
    </>}
    {error && <p role="alert" className="field-error">{error.message ?? 'No se pudo avanzar el desempate.'}</p>}
    <button className="button button-secondary" type="button" disabled={busy}
      onClick={() => void action(tie?.available ? 'advance' : 'open')}>
      {busy ? 'Actualizando…' : 'Actualizar desempate'}
    </button>
  </section>;
}

export function PlayerPodiumTiePanel({ view, client, onRefresh }) {
  const tie = view.podium;
  const [draft, setDraft] = useState('');
  const [accepted, setAccepted] = useState(false);
  const [voted, setVoted] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const sending = useRef(false);

  useEffect(() => {
    setDraft('');
    setAccepted(false);
    setVoted(false);
    setError(null);
  }, [view.game.id, tie?.turn]);

  async function submit(rpc, args) {
    if (sending.current) return;
    sending.current = true;
    setBusy(true);
    setError(null);
    try {
      await roomRpc(client, rpc, { p_game_id: view.game.id, p_turn: tie.turn, ...args });
      if (rpc === 'podium_tie_submit') setAccepted(true);
      else setVoted(true);
      await onRefresh();
    } catch (failure) {
      setError(failure);
      await onRefresh();
    } finally {
      sending.current = false;
      setBusy(false);
    }
  }

  return <section className="podium-tie-mobile" aria-label="Desempate del podio">
    <h2>¡Desempate del podio!</h2>
    {!tie?.available ? <p>Preparando la pregunta extra…</p> : <>
      <p>Se decide el puesto {tie.rank}.º. Los puntos se mantienen.</p>
      <TiedNames players={tie.contenders} />
      {tie.phase === 'answering' && <>
        <h3>{tie.question}</h3>
        {tie.is_contender ? (tie.has_answered || accepted
          ? <p className="mando-confirmed" role="status"><CheckCircle2 size={22} /> Respuesta confirmada.</p>
          : <form className="mando-form" onSubmit={event => {
            event.preventDefault();
            if (draft.trim()) void submit('podium_tie_submit',{p_answer:draft.trim()});
          }}>
            <label htmlFor="podium-tie-answer">Tu respuesta</label>
            <textarea id="podium-tie-answer" maxLength={200} rows={3}
              value={draft} disabled={busy} onChange={event => setDraft(event.target.value)} />
            <button type="submit" className="button button-primary" disabled={busy || !draft.trim()}>
              Enviar respuesta</button>
          </form>)
          : <p>Esta vez votas tú. Espera a que aparezcan las respuestas.</p>}
      </>}
      {tie.phase === 'voting' && <>
        <h3>{tie.question}</h3>
        {!tie.can_vote
          ? <p role="status">{tie.has_voted || voted ? 'Tu voto está confirmado.' : 'No puedes votar en tu propio desempate.'}</p>
          : <div className="podium-tie-choices">
            {(tie.options ?? []).map(option => <button key={option.token}
              className="button button-secondary" type="button"
              disabled={busy || voted}
              onClick={() => void submit('podium_tie_cast',{p_option_token:option.token})}>
              {option.text}
            </button>)}
          </div>}
      </>}
      {tie.phase === 'reveal' && <>
        <p role="status">¡Gana {tie.winner_name}!</p>
        <p>{tieReason[tie.resolution] ?? ''}</p>
        <TieAnswers options={tie.options} showResults />
      </>}
    </>}
    {error && <p className="field-error" role="alert">{error.message ?? 'No se pudo enviar.'}</p>}
  </section>;
}
