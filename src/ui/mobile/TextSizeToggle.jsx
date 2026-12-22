import { setBigText, useBigText } from '../../features/player/bigText.js';
import styles from './mobile.module.css';

// «Modo abuelo»: letra grande en este móvil y, mientras esté puesto, más tiempo para todos en la partida.
export function TextSizeToggle() {
  const on = useBigText();
  return <button type="button" className={styles.textSize} aria-pressed={on} onClick={() => setBigText(!on)}>
    <span aria-hidden="true">Aa</span>
    <span>{on ? 'Modo abuelo: activado' : 'Modo abuelo'}<small>Letra grande y más tiempo para todos</small></span>
  </button>;
}
