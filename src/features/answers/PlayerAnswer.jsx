import { WriteScreen } from '../../ui/mobile/Screens.jsx';
import { GameTimer } from '../../ui/components/GameTimer.jsx';
import { useRef, useState } from 'react';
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

  return <>
    {demo.mode === 'house' && <p>Tu rival es La casa.</p>}
    <GameTimer remaining={seconds === null ? null : seconds * 1000} />
    <WriteScreen question={demo.my_question} drafts={[text]} open={!expired && !busy}
      ready={!busy && !expired && seconds !== null && Boolean(text.trim())} busy={busy}
      error={!expired ? error : null} onSubmit={submit}
      onDraft={(_, value) => setText(Array.from(value).slice(0, MAX_LENGTH).join(''))} />
  </>;
}
