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

// live: se está esperando a que haga algo (escribir, votar, responder). Mientras no lo haga sale apagado, y al
// hacerlo da un saltito: así se ve en directo quién falta.
export function PlayerPortrait({ player, size, state, completed, mood, delay, live = false }) {
  const shownState = live && !completed ? 'waiting' : state;
  const shownMood = mood ?? (live && completed ? 'pop' : undefined);
  return <div className={styles.player}>
    <CharacterPortrait characterId={player?.character_id} size={size} state={shownState} mood={shownMood} delay={delay} />
    {player?.display_name && <span className={styles.chip}>{player.display_name}{completed && <span className={styles.tick} aria-label="Respuesta enviada"> ✓</span>}</span>}
  </div>;
}
