import { asset, CARD_SAFE_AREA } from '../adapters/media.js';
import { AutoFitText } from './AutoFitText.jsx';
import styles from './components.module.css';

export function WinnerEffects() {
  return <>
    <img className={styles.rays} src={asset('fx', 'destello_ganadora.png')} alt="" />
    <img className={styles.crown} src={asset('fx', 'corona_ganadora.png')} alt="" />
  </>;
}

export function VsBadge() {
  return <img className={styles.vs} src={asset('fx', 'vs.png')} alt="Contra" />;
}

export function AnswerCard({ variant, side, state = 'normal', text, revealed = true, winner, onSelect, disabled, selected }) {
  const color = side === 'A' ? 'rosa' : 'azul';
  const file = 'tarjeta_' + variant + '_' + color;
  const { left, top, right, bottom } = CARD_SAFE_AREA[variant];
  const mobile = variant === 'bocadillo';
  const debug = new URLSearchParams(typeof location === 'undefined' ? '' : location.search).get('debug') === 'cards';
  const Tag = onSelect ? 'button' : 'div';
  return <Tag className={styles.card} data-card={side} data-revealed={revealed}
    data-loser={state === 'loser'} data-selected={selected || undefined}
    {...(onSelect ? { type: 'button', disabled, onClick: onSelect, 'aria-pressed': Boolean(selected) } : {})}
    aria-label={side + ' · ' + (Array.isArray(text) ? text.join(' · ') : text ?? '')}
    aria-hidden={!revealed || undefined}>
    {winner && <WinnerEffects />}
    <img className={styles.cardImage} src={asset('cards', file + '.png')} alt="" />
    <img className={styles.cardGray} src={asset('cards', file + '_perdedora.png')} alt="" />
    <div className={styles.safe} data-safe-area data-debug={debug || undefined}
      style={{ inset: top + '% ' + (100 - right) + '% ' + (100 - bottom) + '% ' + left + '%' }}>
      <AutoFitText scrollable={!onSelect && Array.isArray(text)} enabled={revealed} text={text ?? ''} min={mobile ? 16 : 28} max={mobile ? 34 : 96} />
    </div>
  </Tag>;
}
