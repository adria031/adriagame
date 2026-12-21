import { useEffect, useState } from 'react';
import { PlayerPortrait } from '../components/CharacterPortrait.jsx';
import { asset } from '../adapters/media.js';
import styles from './show.module.css';

const SUSPENSE_MS = 1400;
const RESULT_MS = 1900;
const CELEBRATE_MS = 7000;
const buzz = pattern => { try { navigator.vibrate?.(pattern); } catch { /* sin vibración */ } };
const BUZZ = { win: [120, 60, 220], lose: [320], neutral: [60] };

// Los móviles parpadean a la vez: el color sale del reloj (sincronizado por red), no de cuándo llegó la revelación.
function useSyncedBeat(active) {
  const [beat, setBeat] = useState(0);
  useEffect(() => {
    if (!active) return undefined;
    let frame;
    const tick = () => { setBeat(Math.floor(Date.now() / 220) % 3); frame = requestAnimationFrame(tick); };
    tick();
    return () => cancelAnimationFrame(frame);
  }, [active]);
  return beat;
}

function Confetti() {
  return <div className={styles.confetti} aria-hidden="true">{Array.from({ length: 28 }, (_, index) =>
    <i key={index} data-c={index % 5} style={{ '--x': (index * 37) % 100 + '%', '--d': (index % 7) * .18 + 's', '--r': (index * 53) % 360 + 'deg' }} />)}</div>;
}

// Revelación: redoble (todos los móviles en sincronía) y luego el resultado de este jugador.
function Reveal({ moment, me }) {
  const [stage, setStage] = useState('suspense');
  const beat = useSyncedBeat(stage === 'suspense');
  useEffect(() => {
    buzz([30, 60, 30, 60, 30, 60, 30, 60, 30, 60, 30, 60, 40]);
    if (moment.hold) return undefined;
    const show = setTimeout(() => { setStage('result'); buzz(BUZZ[moment.tone]); }, SUSPENSE_MS);
    const hide = setTimeout(() => setStage('done'), SUSPENSE_MS + RESULT_MS);
    return () => { clearTimeout(show); clearTimeout(hide); };
  }, [moment.tone, moment.hold]);
  if (stage === 'done') return null;
  if (stage === 'suspense') return <div className={styles.suspense} data-beat={beat} role="status">
    <strong>{moment.hold ? moment.title : '¡Redoble…!'}</strong><span>Mira la tele</span></div>;
  return <div className={styles.result} data-tone={moment.tone} role="status">
    {moment.tone === 'win' && <Confetti />}
    {me && <PlayerPortrait player={me} size={150} />}
    <strong>{moment.title}</strong>
    {moment.detail && <span>{moment.detail}</span>}
  </div>;
}

// Final: corona y confeti para quien gana, «Ha ganado…» para el resto; después, la ficha personal.
function Finale({ moment, me, lines, awards }) {
  const [stage, setStage] = useState('celebrate');
  useEffect(() => {
    buzz(moment.me ? [200, 90, 200, 90, 500] : [80]);
    const next = setTimeout(() => setStage('card'), CELEBRATE_MS);
    return () => clearTimeout(next);
  }, [moment.me]);
  if (stage === 'closed') return null;
  if (stage === 'celebrate') return <button type="button" className={styles.finale} data-me={moment.me || undefined}
    onClick={() => setStage('card')} aria-label="Ver tu ficha">
    {moment.me && <Confetti />}
    <div className={styles.crowned}>
      {moment.me && <img className={styles.glow} src={asset('fx', 'destello_ganadora.png')} alt="" />}
      <div className={styles.winners}>{(moment.me ? [me] : moment.winners).filter(Boolean).slice(0, 3).map(player =>
        <div key={player.player_id} className={styles.winner}>
          <img className={styles.crown} src={asset('fx', 'corona_ganadora.png')} alt="" />
          <PlayerPortrait player={player} size={moment.me || moment.winners.length === 1 ? 190 : 120} />
        </div>)}</div>
    </div>
    <strong>{moment.me ? (moment.winners.length > 1 ? '¡Habéis empatado arriba!' : '¡Has ganado!')
      : `¡${moment.winners.length > 1 ? 'Han ganado' : 'Ha ganado'} ${moment.winners.map(player => player.display_name).join(' y ')}!`}</strong>
    <span>Toca para ver tu ficha</span>
  </button>;
  return <section className={styles.card} aria-label="Tu ficha">
    <header>{me && <PlayerPortrait player={me} size={110} />}
      <div><p>Tu ficha</p><strong>{moment.position ? `${moment.position}.º de ${moment.total}` : '¡Partida terminada!'}</strong>
        {moment.score && <span>{moment.score}</span>}</div>
    </header>
    {(lines.length > 0 || awards.length > 0) && <ul>
      {awards.map(award => <li key={award.title} data-award="true"><img src={award.icon} alt="" />{award.title}</li>)}
      {lines.map(line => <li key={line}>{line}</li>)}
    </ul>}
    <button type="button" onClick={() => setStage('closed')}>Cerrar</button>
  </section>;
}

// Quien lo usa decide qué momentos son nuevos (no se repiten al recargar la página).
export function ShowMoments({ reveal, finale, me, lines = [], awards = [] }) {
  return <>
    {reveal && !finale && <Reveal key={reveal.key} moment={reveal} me={me} />}
    {finale && <Finale key={finale.key} moment={finale} me={me} lines={lines} awards={awards} />}
  </>;
}
