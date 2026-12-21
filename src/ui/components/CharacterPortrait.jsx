import { portraitId } from '../adapters/characters.js';
import { asset } from '../adapters/media.js';
import styles from './components.module.css';

// mood: el personaje reacciona a lo que pasa (win salta, lose se encoge, dance baila, pop aparece). delay en segundos.
export function CharacterPortrait({ characterId, size = 120, state = 'normal', mood, delay = 0 }) {
  const id = portraitId(characterId);
  return id ? <img className={styles.portrait} data-state={state} data-mood={mood || undefined}
    style={mood ? { '--mood-delay': delay + 's' } : undefined} src={asset('characters', id + '.png')}
    width={size} height={size} decoding="async" alt="" /> : null;
}

export function PlayerPortrait({ player, size, state, completed, mood, delay }) {
  return <div className={styles.player}>
    <CharacterPortrait characterId={player?.character_id} size={size} state={state} mood={mood} delay={delay} />
    {player?.display_name && <span className={styles.chip}>{player.display_name}{completed && <span className={styles.tick} aria-label="Respuesta enviada"> ✓</span>}</span>}
  </div>;
}
