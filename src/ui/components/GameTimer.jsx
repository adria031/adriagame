import { useEffect, useId, useRef } from 'react';
import { playSfx, setTimerTension } from '../../features/lobby/sfxBus.js';
import styles from './components.module.css';

// En la tele, con sfx activo: tic-tac en los 5 últimos segundos y bocina al llegar a cero.
// La bocina solo suena si la cuenta atrás llega a cero sola (no si todos terminan antes).
function useTimerSfx(seconds, active) {
  const previous = useRef(null);
  const id = useId();
  const tense = active && seconds !== null && seconds > 0 && seconds <= 10;
  useEffect(() => { setTimerTension(id, tense); }, [id, tense]);
  useEffect(() => () => setTimerTension(id, false), [id]);
  useEffect(() => {
    const before = previous.current;
    previous.current = seconds;
    if (!active || seconds === null || before === null || seconds >= before) return;
    if (seconds >= 1 && seconds <= 5) playSfx('tic', 'tic' + seconds);
    else if (seconds === 0 && before <= 2) playSfx('bocina');
  }, [seconds, active]);
}

export function GameTimer({ remaining, paused, sfx = false }) {
  const seconds = remaining === null || remaining === undefined ? null : Math.ceil(remaining / 1000);
  useTimerSfx(seconds, sfx && !paused);
  if (seconds === null) return null;
  return <span className={styles.timer} data-urgent={seconds <= 5 && !paused}>
    {paused && 'En pausa · '}
    <span role="timer" aria-label="Tiempo restante">{seconds} s</span>
  </span>;
}
