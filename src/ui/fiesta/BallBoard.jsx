import { useEffect, useMemo, useRef, useState } from 'react';
import { BOARD, FRAME_SECONDS, PEGS, SLOTS, findDrop } from '../../features/fiesta/ballPhysics.js';
import { portraitId } from '../adapters/characters.js';
import { asset } from '../adapters/media.js';
import { useReducedMotion } from '../components/GameBackground.jsx';
import styles from './fiesta.module.css';

export const SLOT_STYLE = {
  respondelo: { color: 'var(--pink)', label: 'Respóndelo', icon: 'icono_respondelo' },
  doble: { color: 'var(--purple)', label: 'x2', icon: 'casilla_doble' },
  adivinalo: { color: 'var(--yellow)', label: 'Adivínalo', icon: 'icono_adivinalo' },
  rebote: { color: 'var(--orange)', label: '↕', icon: 'casilla_rebote' },
  mentiroso: { color: 'var(--cyan)', label: 'Mentiroso', icon: 'icono_mentiroso' },
  dibujalo: { color: 'var(--orange)', label: 'Dibújalo', icon: 'icono_dibujalo' },
};

const fiestaAsset = name => asset('fiesta', name + '.png');

// Tablero de La Bola. La caída se calcula con la física determinista a partir de la casilla y la
// semilla del servidor; el reloj de la fase sitúa la bola, así que una TV recargada sigue en el mismo punto.
export function BallBoard({ phase, ball, elapsedMs, onPeg, onLand, height = 930 }) {
  const reduced = useReducedMotion();
  const falling = phase === 'drop' && ball?.seed != null;
  const drop = useMemo(() => falling ? findDrop(ball.slot, Number(ball.seed), ball.covered ?? []) : null,
    [falling, ball?.slot, ball?.seed, JSON.stringify(ball?.covered)]);
  const covered = new Set(phase === 'drop' ? ball?.covered ?? [] : ball?.covered_now ?? []);
  const landedSlot = phase === 'drop' || phase === 'surprise' || phase === 'announce' ? ball?.slot : null;

  // Reloj local suave: parte del tiempo de la fase y avanza con requestAnimationFrame.
  const origin = useRef(0);
  const key = phase + ':' + ball?.seed + ':' + ball?.drop;
  const [now, setNow] = useState(0);
  useMemo(() => { origin.current = performance.now() - elapsedMs; }, [key]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    let frame;
    const loop = () => { setNow(performance.now() - origin.current); frame = requestAnimationFrame(loop); };
    frame = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(frame);
  }, [key]);

  let position = [500, 70];
  let index = 0;
  let landed = false;
  if (drop) {
    // Medio segundo de suspense antes de soltar.
    const t = Math.max(0, now - 500) / 1000;
    index = reduced ? drop.frames.length - 1 : Math.min(drop.frames.length - 1, Math.floor(t / FRAME_SECONDS));
    position = drop.frames[index];
    landed = index === drop.frames.length - 1;
  } else if (landedSlot != null && landedSlot >= 0) {
    const slot = SLOTS[landedSlot];
    position = [(slot.from + slot.to) / 2, BOARD.height - BOARD.ball];
    landed = true;
  }
  if (phase === 'surprise' && ball?.target === 'rebote' && !reduced) {
    // ¡Rebote! La bola sale disparada hacia arriba.
    const t = Math.min(1, now / 1400);
    position = [position[0] + (500 - position[0]) * t, (BOARD.height - BOARD.ball) - (BOARD.height - 150) * (1 - (1 - t) ** 3)];
    landed = false;
  }

  // Sonidos: cada clavija golpeada y la llegada a la casilla.
  const heard = useRef(new Set());
  useEffect(() => { heard.current = new Set(); }, [key]);
  useEffect(() => {
    if (!drop) return;
    for (const hit of drop.hits) {
      const id = (hit.peg ?? 'lid' + hit.lid) + ':' + hit.frame;
      if (hit.frame <= index && !heard.current.has(id)) { heard.current.add(id); onPeg?.(id); }
    }
    if (landed && !heard.current.has('land')) { heard.current.add('land'); onLand?.(); }
  }, [index, landed, drop]); // eslint-disable-line react-hooks/exhaustive-deps

  const flash = new Set(drop ? drop.hits.filter(hit => hit.peg != null && index - hit.frame >= 0 && index - hit.frame < 8).map(hit => hit.peg) : []);
  // Ya en la casilla, la bola se queda encima del icono y deja ver el nombre.
  position = [position[0], Math.min(position[1], BOARD.height - 125)];
  const character = portraitId(ball?.character_id);
  const r = Math.round(BOARD.ball * 1.45);
  const scale = height / BOARD.height;
  return <svg className={styles.board} viewBox={`-20 -20 ${BOARD.width + 40} ${BOARD.height + 40}`}
    width={(BOARD.width + 40) * scale} height={height} role="img" aria-label="Tablero de La Bola">
    <defs>
      <clipPath id="ball-clip"><circle r={r - 2} /></clipPath>
    </defs>
    <rect x="-12" y="-12" width={BOARD.width + 24} height={BOARD.height + 24} rx="46" className={styles.boardShadow} />
    <rect x="-16" y="-16" width={BOARD.width + 24} height={BOARD.height + 24} rx="46" className={styles.boardFrame} />
    {SLOTS.map((slot, n) => {
      const look = SLOT_STYLE[slot.kind];
      const width = slot.to - slot.from;
      const hit = landed && landedSlot === n;
      return <g key={slot.kind} data-kind={slot.kind} className={styles.slot} data-hit={hit}>
        <rect x={slot.from + 6} y={BOARD.slotTop} width={width - 12} height={BOARD.height - BOARD.slotTop - 6} rx="18"
          fill={look.color} className={styles.slotBox} />
        {look.icon && <image href={fiestaAsset(look.icon)} x={slot.from + width / 2 - (width > 150 ? 52 : 36)}
          y={BOARD.slotTop + (width > 150 ? 14 : 30)} width={width > 150 ? 104 : 72} height={width > 150 ? 104 : 72} />}
        <text x={slot.from + width / 2} y={BOARD.height - 32} className={styles.slotLabel}
          fontSize={width > 150 ? 34 : 40}>{look.label}</text>
        {covered.has(n) && <g className={styles.played}>
          <rect x={slot.from + 2} y={BOARD.slotTop - 8} width={width - 4} height={BOARD.height - BOARD.slotTop} rx="16" />
          <image href={fiestaAsset('cartel_ya_jugado')} x={slot.from + width / 2 - Math.min(width, 250) / 2 + 4}
            y={BOARD.slotTop + 26} width={Math.min(width, 250) - 8} height={(Math.min(width, 250) - 8) * 0.62} />
        </g>}
      </g>;
    })}
    {SLOTS.slice(1).map(slot => <line key={slot.from} x1={slot.from} x2={slot.from} y1={BOARD.slotTop - 10}
      y2={BOARD.height} className={styles.divider} />)}
    {PEGS.map(peg => <circle key={peg.id} cx={peg.x} cy={peg.y} r={BOARD.peg + 3}
      className={styles.peg} data-flash={flash.has(peg.id)} />)}
    <g transform={`translate(${position[0]} ${position[1]})`} className={styles.ball} data-landed={landed}
      data-waiting={phase === 'ball'}>
      <circle r={r + 4} className={styles.ballRing} />
      {character ? <image href={asset('characters', character + '.png')} x={-r * 1.25} y={-r * 1.25} width={r * 2.5}
        height={r * 2.5} clipPath="url(#ball-clip)" preserveAspectRatio="xMidYMid slice" />
        : <circle r={r - 2} fill="var(--mint)" />}
    </g>
  </svg>;
}
