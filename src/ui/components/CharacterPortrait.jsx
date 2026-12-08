import { portraitId } from '../adapters/characters.js';
import { asset } from '../adapters/media.js';
import styles from './components.module.css';

export function CharacterPortrait({ characterId, size = 120, state = 'normal' }) {
  const id = portraitId(characterId);
  return id ? <img className={styles.portrait} data-state={state} src={asset('characters', id + '.png')}
    width={size} height={size} decoding="async" alt="" /> : null;
}

export function PlayerPortrait({ player, size, state, completed }) {
  return <div className={styles.player}>
    <CharacterPortrait characterId={player?.character_id} size={size} state={state} />
    {player?.display_name && <span className={styles.chip}>{player.display_name}{completed && <span className={styles.tick} aria-label="Respuesta enviada"> ✓</span>}</span>}
  </div>;
}
