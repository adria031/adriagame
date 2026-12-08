import { AnswerCard } from './AnswerCard.jsx';
import { GameBackground } from './GameBackground.jsx';
import styles from './final.module.css';

const tieTitle = { answering: 'Pregunta extra', voting: 'Votación del desempate',
  reveal: '¡Tenemos veredicto!', resolved: 'Podio decidido' };
const tieReason = {
  votes: 'Decidido por la votación de los demás participantes.',
  no_electors: 'Sin electores disponibles: desempate automático.',
  no_answers: 'Sin respuestas tras varios intentos: desempate automático.',
  draw_after_retries: 'Tras varios empates, se ha aplicado el sorteo de desempate.',
};

function TiedNames({ players }) {
  return <div className={styles.names}>
    {(players ?? []).map(player => <strong key={player.player_id}>{player.display_name}</strong>)}
  </div>;
}

function TieAnswers({ options, showResults = false, phone = false }) {
  return <div className={phone ? styles.options : styles.tieCards}>
    {(options ?? []).map((option, i) => <article key={option.token}>
      <AnswerCard variant={phone ? 'bocadillo' : 'nube'} side={i % 2 ? 'B' : 'A'} text={option.text} />
      {showResults && <p>{option.author_name} · {option.votes} votos</p>}
    </article>)}
  </div>;
}

export function HostTie({ tie, busy, error, action, motion }) {
  return <section className={styles.tieHost} aria-live="polite">
    <GameBackground scene="podium" motion={motion} />
    <div>
      <h2>¡Desempate del podio!</h2>
      <p>Los puntos no cambian. Solo decidimos el orden de los puestos.</p>
    </div>
    {!tie?.available ? <p>Preparando la pregunta extra…</p> : <>
      <h3>{tieTitle[tie.phase]}</h3>
      <p>Se decide el puesto {tie.rank}.º · Intento {tie.attempt}</p>
      <TiedNames players={tie.contenders} />
      {tie.question && <h3 className={styles.question}>{tie.question}</h3>}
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
    {error && <p role="alert" className={styles.error}>{error.message ?? 'No se pudo avanzar el desempate.'}</p>}
    <button className={styles.option} type="button" disabled={busy}
      onClick={() => void action(tie?.available ? 'advance' : 'open')}>
      {busy ? 'Actualizando…' : 'Actualizar desempate'}
    </button>
  </section>;
}

export function MobileTie({ tie, busy, error, draft, setDraft, accepted, voted, submit }) {
  return <section className={styles.mobile} aria-label="Desempate del podio">
    <h2>¡Desempate del podio!</h2>
    {!tie?.available ? <p>Preparando la pregunta extra…</p> : <>
      <p>Se decide el puesto {tie.rank}.º. Los puntos se mantienen.</p>
      <TiedNames players={tie.contenders} />
      {tie.phase === 'answering' && <>
        <h3>{tie.question}</h3>
        {tie.is_contender ? (tie.has_answered || accepted
          ? <p className={styles.receipt} role="status">Respuesta confirmada.</p>
          : <form className={styles.form} onSubmit={event => {
            event.preventDefault();
            if (draft.trim()) void submit('podium_tie_submit',{p_answer:draft.trim()});
          }}>
            <label htmlFor="podium-tie-answer">Tu respuesta</label>
            <textarea id="podium-tie-answer" maxLength={200} rows={3}
              value={draft} disabled={busy} onChange={event => setDraft(event.target.value)} />
            <button type="submit" className={styles.option} disabled={busy || !draft.trim()}>
              Enviar respuesta</button>
          </form>)
          : <p>Esta vez votas tú. Espera a que aparezcan las respuestas.</p>}
      </>}
      {tie.phase === 'voting' && <>
        <h3>{tie.question}</h3>
        {!tie.can_vote
          ? <p role="status">{tie.has_voted || voted ? 'Tu voto está confirmado.' : 'No puedes votar en tu propio desempate.'}</p>
          : <div className={styles.options}>
            {(tie.options ?? []).map(option => <button key={option.token}
              className={styles.option} type="button"
              disabled={busy || voted}
              onClick={() => void submit('podium_tie_cast',{p_option_token:option.token})}>
              {option.text}
            </button>)}
          </div>}
      </>}
      {tie.phase === 'reveal' && <>
        <p role="status">¡Gana {tie.winner_name}!</p>
        <p>{tieReason[tie.resolution] ?? ''}</p>
        <TieAnswers options={tie.options} showResults phone />
      </>}
    </>}
    {error && <p className={styles.error} role="alert">{error.message ?? 'No se pudo enviar.'}</p>}
  </section>;
}
