import { useRef, useState } from 'react';
import { Sparkles } from 'lucide-react';
import { roomRpc } from '../../lib/supabase/lobby.js';
import { useAnswerClock } from './useAnswerClock.js';

const MAX_LENGTH = 200;

export function PlayerAnswer({ view, client }) {
  const demo = view.answer_demo;
  const seconds = useAnswerClock(view);
  const [text, setText] = useState('');
  const [receipt, setReceipt] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const sending = useRef(false);

  async function submit(event) {
    event.preventDefault();
    if (sending.current || seconds === 0 || !text.trim()) return;
    sending.current = true;
    setBusy(true);
    setError(null);
    try {
      const result = await roomRpc(client, 'submit_answer', { p_duel_id: demo.duel_id, p_text: text });
      setReceipt(result.submitted === true);
    } catch (failure) {
      if (failure.code === 'ANSWER_ALREADY_SUBMITTED') setReceipt(true);
      else setError(failure);
    } finally {
      sending.current = false;
      setBusy(false);
    }
  }

  if (demo.submitted || receipt) return <p className="answer-confirmed" role="status">Respuesta enviada</p>;
  if (demo.status === 'closed') return <p>{demo.submitted === false ? 'Se acabó el tiempo.' : 'Duelo cerrado. Mira la televisión.'}</p>;
  if (!demo.my_question) return <p>Esperando tu turno.</p>;
  const expired = seconds === 0 || error?.code === 'ANSWER_DEADLINE_PASSED';

  return (
    <form className="answer-form" onSubmit={submit}>
      {demo.mode === 'house' && <p className="adult-caption">Tu rival es La casa.</p>}
      <p className="answer-prompt">{demo.my_question}</p>
      {seconds !== null && <p className="answer-clock" role="timer" aria-label="Tiempo restante">{seconds} s</p>}
      {expired && !busy ? <p role="status">Se acabó el tiempo.</p> : <>
        <label htmlFor="duel-answer">Tu respuesta</label>
        <textarea id="duel-answer" rows={4} value={text} disabled={busy} aria-describedby="answer-length"
          onChange={(event) => setText(Array.from(event.target.value).slice(0, MAX_LENGTH).join(''))} />
        <p className="answer-length" id="answer-length">{Array.from(text).length}/{MAX_LENGTH} caracteres</p>
        <button className="button button-primary player-submit" type="submit"
          disabled={busy || seconds === null || !text.trim()}>
          {busy ? 'Enviando…' : 'Enviar respuesta'} <Sparkles size={19} aria-hidden="true" />
        </button>
      </>}
      {error && !expired && <p className="field-error" role="alert">{error.message}</p>}
    </form>
  );
}
