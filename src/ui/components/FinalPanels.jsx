import { GameBackground } from './GameBackground.jsx';
import styles from './final.module.css';

const OPTIONS = {
  rematch: { title: 'Revancha', description: 'Otra partida con puntos desde cero' },
  championship: { title: 'Campeonato', description: 'Seguir sumando los puntos' },
  finish: { title: 'Finalizar', description: 'Terminar el concurso' },
};

function readableChoice(choice) { return OPTIONS[choice]?.title ?? choice; }

function Options({ ballot, onVote, disabled }) {
  return <div className={styles.options} role="group" aria-label="Elige qué hacer después del podio">
    {ballot.options.map(choice => {
      const option = OPTIONS[choice];
      if (!option) return null;
      return <button className={styles.option} type="button" key={choice}
        onClick={() => onVote(choice)} disabled={disabled || Boolean(ballot.my_vote)}>
        <span><strong>{option.title}</strong><small>{option.description}</small></span>
      </button>;
    })}
  </div>;
}

function BallotSummary({ ballot }) {
  if (ballot.status === 'unresolved') return <p role="status">La votación ha quedado pendiente. El anfitrión debe actualizar el concurso.</p>;
  if (ballot.status === 'resolved') return <div className={styles.summary} role="status">
    <strong>{ballot.resolution_method === 'draw_after_second_tie'
      ? `Dos votaciones empatadas: el sorteo de desempate ha elegido ${readableChoice(ballot.winner)}.`
      : `¡Habéis elegido ${readableChoice(ballot.winner)}!`}</strong>
    <ul>{ballot.options.map(choice => <li key={choice}>{readableChoice(choice)}: {ballot.tally?.[choice] ?? 0} votos</li>)}</ul>
    <p>{ballot.winner === 'finish' ? '¡Gracias por jugar a Adria Game!' : 'Preparando el siguiente concurso…'}</p>
  </div>;
  return <p role="status">{ballot.votes_cast} de {ballot.eligible} votos recibidos.
    {ballot.round === 2 ? ' Segunda votación: solo las opciones empatadas.' : ''}</p>;
}

export function HostFinal({ ballot, busy, error, action, motion }) {
  const finished = ballot?.status === 'resolved' && ballot.winner === 'finish';
  return <section className={styles.host} data-status={ballot?.status} aria-label="Decisión después del podio">
    {ballot?.available && <GameBackground scene="podium" motion={motion} />}
    <h3>{finished ? 'Fin del concurso' : '¿Seguimos jugando?'}</h3>
    {!ballot?.available ? <>
      <p>Elegid desde el móvil cómo continúa la fiesta.</p>
      <button type="button" className={styles.option} disabled={busy}
        onClick={() => void action('open')}>Abrir votación</button>
    </> : <>
      <BallotSummary ballot={ballot} />
      {['open','runoff'].includes(ballot.status) && <><div className={styles.options} aria-hidden="true">{ballot.options.map(choice=><span key={choice}>{readableChoice(choice)}</span>)}</div><p>Votad desde el móvil</p><button className={styles.option} disabled={busy} onClick={() => void action('advance')}>Avanzar</button></>}
      {ballot.status === 'resolved' && ['rematch','championship'].includes(ballot.winner) &&
        <button type="button" className={styles.option} disabled={busy}
          onClick={() => void action('continue')}>Continuar partida</button>}
    </>}
    {error && <p className={styles.error} role="alert">{error.message ?? 'No se pudo actualizar la votación.'}</p>}
  </section>;
}

export function MobileFinal({ ballot, busy, error, accepted, vote }) {
  const finished = ballot?.status === 'resolved' && ballot.winner === 'finish';
  return <section className={styles.mobile} aria-label="Tu votación final">
    <h2>{finished ? 'Fin del concurso' : '¿Qué hacemos ahora?'}</h2>
    {!ballot?.available ? <p>Preparando la votación final…</p> : <>
      {['open','runoff'].includes(ballot.status) && (ballot.my_vote || accepted
        ? <p className={styles.receipt} role="status">Voto confirmado: {readableChoice(ballot.my_vote ?? accepted)}. Mira la televisión.</p>
        : <Options ballot={ballot} disabled={busy} onVote={choice => void vote(choice)} />)}
      {busy && <p role="status">Enviando tu voto…</p>}
      <BallotSummary ballot={ballot} />
    </>}
    {error && <p className={styles.error} role="alert">{error.message ?? 'No se pudo enviar el voto.'}</p>}
  </section>;
}
