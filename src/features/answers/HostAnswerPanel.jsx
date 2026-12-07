import { useAnswerClock } from './useAnswerClock.js';
import { ADULT_NOTICE } from './AdultNotice.jsx';
import './answers.css';

export function HostAnswerPanel({ view, disabled, onAction }) {
  const demo = view.answer_demo;
  const seconds = useAnswerClock(view);

  if (!demo) return (
    <section className="host-answer-panel" aria-label="Duelo de prueba">
      <p className="adult-caption">{ADULT_NOTICE}</p>
      <button className="button button-primary" type="button" disabled={disabled}
        onClick={() => onAction('start_answer_demo')}>Probar primera pregunta</button>
    </section>
  );

  if (demo.status === 'closed') return (
    <section className="host-answer-panel answer-review" aria-label="Respuestas cerradas" tabIndex={0}>
      <h2>Respuestas cerradas</h2>
      <p>{demo.question}</p>
      <ul>{demo.answers?.map((answer) => (
        <li key={answer.is_house ? 'house' : answer.player_id}>
          <strong>{answer.display_name}</strong>
          <p>{answer.answer_text ?? 'Sin respuesta'}</p>
        </li>
      ))}</ul>
    </section>
  );

  return (
    <section className="host-answer-panel" aria-label="Progreso del duelo">
      <div className="answer-progress">
        <p role="status">{demo.submitted_count}/{demo.total} {demo.total === 1 ? 'respuesta recibida' : 'respuestas recibidas'}</p>
        {demo.mode === 'house' && <p>Duelo contra La casa</p>}
        <progress value={demo.submitted_count} max={demo.total} aria-label="Respuestas recibidas" />
      </div>
      {seconds !== null && <span className="answer-clock" role="timer" aria-label="Tiempo restante">{seconds} s</span>}
      <button className="button button-primary" type="button" disabled={disabled || seconds !== 0}
        onClick={() => onAction('close_answer_demo')}>Ver respuestas</button>
    </section>
  );
}
