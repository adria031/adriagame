import { emitStage } from '../../features/presenter/stageBus.js';
import styles from './podiumActions.module.css';

export function PodiumActions({ busy, onRematch, onChampionship, onLobby, onClose }) {
  return <nav className={styles.actions} aria-label="Después del podio">
    <button disabled={busy || !onRematch} onClick={onRematch}>Revancha</button>
    <button disabled={busy || !onChampionship} onClick={onChampionship}>Campeonato</button>
    <button disabled={busy || !onLobby} onClick={onLobby}>Cambiar de juego</button>
    <button disabled={busy || !onClose} onClick={onClose}>Finalizar sesión</button>
    <button type="button" onClick={() => emitStage({ type: 'credits' })}>Créditos</button>
  </nav>;
}
