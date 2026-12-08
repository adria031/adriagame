import styles from './components.module.css';

export function GameTimer({ remaining, paused }) {
  if (remaining === null || remaining === undefined) return null;
  const seconds = Math.ceil(remaining / 1000);
  return <span className={styles.timer} data-urgent={seconds <= 5 && !paused}>
    {paused && 'En pausa · '}
    <span role="timer" aria-label="Tiempo restante">{seconds} s</span>
  </span>;
}
