import { useEffect, useState } from 'react';
import { onStage } from '../../features/presenter/stageBus.js';
import { onTension, playSfx } from '../../features/lobby/sfxBus.js';
import { PlayerPortrait } from '../components/CharacterPortrait.jsx';
import styles from './stageFx.module.css';

const FLASH_MS = 1600;
const SPOT_MS = 3300;

// Luces de plató de la tele: penumbra con focos en los últimos segundos, destello dorado o rojo con las
// pullitas, y el foco al protagonista. Solo pinta encima; no se puede tocar ni cambia nada del juego.
export function StageFx() {
  const [tense, setTense] = useState(false);
  const [flash, setFlash] = useState(null);
  const [spot, setSpot] = useState(null);
  useEffect(() => onTension(setTense), []);
  useEffect(() => onStage(event => {
    if (event.type === 'flash') setFlash({ color: event.color, id: Date.now() });
    if (event.type === 'spot' && event.player) setSpot({ ...event, id: Date.now() });
  }), []);
  useEffect(() => {
    if (!flash) return undefined;
    const timer = setTimeout(() => setFlash(null), FLASH_MS);
    return () => clearTimeout(timer);
  }, [flash]);
  useEffect(() => {
    if (!spot) return undefined;
    const timer = setTimeout(() => setSpot(null), SPOT_MS);
    return () => clearTimeout(timer);
  }, [spot]);
  return <>
    <div className={styles.lights} data-tense={tense || undefined} aria-hidden="true"><i /><i /></div>
    {flash && <div key={flash.id} className={styles.flash} data-color={flash.color} aria-hidden="true" />}
    {spot && <div key={spot.id} className={styles.spot} role="status">
      <div className={styles.star}>
        <PlayerPortrait player={{ ...spot.player, display_name: '' }} size={340} mood="win" delay={.3} />
        <strong>{spot.player.display_name}</strong>
        {spot.title && <p>{spot.title}</p>}
      </div>
    </div>}
  </>;
}

// Entrada triunfal en la sala de espera: el personaje salta a escena con su nombre en grande.
export function ArrivalBanner({ player }) {
  if (!player) return null;
  return <div key={player.id ?? player.player_id} className={styles.arrival} role="status">
    <div className={styles.arrivalBand}>
      <PlayerPortrait player={{ ...player, display_name: '' }} size={230} mood="win" delay={.35} />
      <div><p>¡Llega a la fiesta…</p><strong>{player.display_name}!</strong></div>
    </div>
  </div>;
}

// 3, 2, 1… ¡YA! gigante. «ms» = milisegundos desde que empezó la cuenta (3 s de números y el «¡YA!» al final).
export const COUNTDOWN_MS = 3600;
export function countdownStep(ms) {
  if (ms < 0) return null;
  return ms < 1000 ? '3' : ms < 2000 ? '2' : ms < 3000 ? '1' : ms < COUNTDOWN_MS ? '¡YA!' : null;
}
export function BigCountdown({ ms, phone = false }) {
  const step = countdownStep(ms);
  // Tic en la tele (si los efectos están puestos) y vibración en el móvil, a cada número.
  useEffect(() => {
    if (!step) return;
    if (step.length === 1) playSfx('tic', 'count' + step);
    if (phone) { try { navigator.vibrate?.(step.length > 1 ? [300] : [70]); } catch { /* sin vibración */ } }
  }, [step, phone]);
  if (!step) return null;
  return <div className={styles.countdown} data-phone={phone || undefined} aria-live="assertive">
    <strong key={step} data-go={step.length > 1 || undefined}>{step}</strong>
  </div>;
}
