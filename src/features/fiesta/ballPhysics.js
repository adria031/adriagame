// La Bola: física determinista de un tablero de clavijas.
// El servidor decide la casilla y una semilla; cada pantalla simula la caída con esta misma física y
// prueba semillas en orden, a partir de la recibida, hasta encontrar la primera trayectoria que acaba
// en la casilla decidida. Solo se usan sumas, productos, divisiones y raíces cuadradas, que dan el
// mismo resultado en todos los navegadores (IEEE 754), y un generador pseudoaleatorio entero.

export const BOARD = Object.freeze({
  width: 1000,
  height: 1240,
  ball: 27,
  peg: 11,
  slotTop: 1040,
  gravity: 2600,
  step: 1 / 240,
  maxSeconds: 6.4,
});

// Casillas de izquierda a derecha: Respóndelo, Doble o nada, Adivínalo, Mentiroso, Rebote, Dibújalo
// (mismo orden que game_private.fiesta_slot en el servidor).
export const SLOTS = Object.freeze([
  { kind: 'respondelo', from: 0, to: 203 },
  { kind: 'doble', from: 203, to: 298 },
  { kind: 'adivinalo', from: 298, to: 500 },
  { kind: 'mentiroso', from: 500, to: 702 },
  { kind: 'rebote', from: 702, to: 797 },
  { kind: 'dibujalo', from: 797, to: 1000 },
]);

export const PEGS = Object.freeze((() => {
  const pegs = [];
  for (let row = 0; row < 9; row += 1) {
    const y = 230 + row * 88;
    const odd = row % 2 === 1;
    // Sin clavijas pegadas a las paredes: la bola nunca queda encajada contra el borde.
    const count = odd ? 9 : 8;
    for (let i = 0; i < count; i += 1) {
      const x = (odd ? 100 : 150) + i * 100;
      pegs.push({ x, y, id: row * 10 + i });
    }
  }
  return pegs;
})());

// Generador mulberry32: enteros de 32 bits, idéntico en todos los motores de JavaScript.
export function random(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6D2B79F5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function slotAt(x) {
  return SLOTS.findIndex(slot => x >= slot.from && x < slot.to);
}

// Simula una caída. covered: casillas tapadas con «¡Ya jugado!», donde la bola rebota.
export function simulate(seed, covered = [], { sample = 4 } = {}) {
  const rand = random(seed);
  const { ball, peg, gravity, step, slotTop, width, height } = BOARD;
  let x = 500 + (rand() - 0.5) * 160;
  let y = 70;
  let vx = (rand() - 0.5) * 260;
  let vy = 0;
  const frames = [];
  const hits = [];
  const lids = new Set(covered);
  const walls = SLOTS.slice(1).map(slot => slot.from);
  const touchRadius = ball + peg;
  let lastPeg = -1;
  const limit = Math.round(BOARD.maxSeconds / step);
  for (let i = 0; i <= limit; i += 1) {
    if (i % sample === 0) frames.push([Math.round(x * 10) / 10, Math.round(y * 10) / 10]);
    vy += gravity * step;
    x += vx * step;
    y += vy * step;

    if (x < ball) { x = ball; vx = -vx * 0.5; }
    if (x > width - ball) { x = width - ball; vx = -vx * 0.5; }

    if (y > 180 && y < slotTop) {
      for (const p of PEGS) {
        const dy = y - p.y;
        if (dy > touchRadius || dy < -touchRadius) continue;
        const dx = x - p.x;
        if (dx > touchRadius || dx < -touchRadius) continue;
        const distance2 = dx * dx + dy * dy;
        if (distance2 >= touchRadius * touchRadius || distance2 === 0) continue;
        const distance = Math.sqrt(distance2);
        const nx = dx / distance;
        const ny = dy / distance;
        x = p.x + nx * touchRadius;
        y = p.y + ny * touchRadius;
        const along = vx * nx + vy * ny;
        if (along < 0) {
          vx -= 1.45 * along * nx;
          vy -= 1.45 * along * ny;
          // Un poco de efecto: un empujón lateral distinto en cada choque.
          vx += (rand() - 0.5) * 120;
          if (p.id !== lastPeg) hits.push({ peg: p.id, frame: Math.floor(i / sample) });
          lastPeg = p.id;
        }
      }
    }

    if (y > slotTop - ball) {
      // Separadores entre casillas: rebote lateral.
      for (const wall of walls) {
        const dx = x - wall;
        if (dx > -ball * 0.6 && dx < ball * 0.6 && y > slotTop - ball * 0.4) {
          if (y < slotTop + 10 && vy > 0) {
            // Bailando en el borde: la bola se balancea y cae hacia un lado.
            vx += (dx === 0 ? (rand() < 0.5 ? -1 : 1) : dx > 0 ? 1 : -1) * 260;
            vy = -vy * 0.25;
          } else {
            x = wall + (dx >= 0 ? ball * 0.6 : -ball * 0.6);
            vx = -vx * 0.4;
          }
        }
      }
      const index = slotAt(x);
      if (lids.has(index) && y > slotTop - ball && y < slotTop + 20 && vy > 0) {
        // Casilla tapada: rebota con fuerza y sale hacia la casilla abierta más cercana.
        y = slotTop - ball;
        vy = -Math.max(520, vy * 0.75);
        const open = SLOTS.map((slot, n) => ({ n, center: (slot.from + slot.to) / 2 })).filter(slot => !lids.has(slot.n));
        const nearest = open.reduce((best, slot) => Math.abs(slot.center - x) < Math.abs(best.center - x) ? slot : best, open[0]);
        vx = (nearest.center > x ? 1 : -1) * (180 + rand() * 160);
        hits.push({ lid: index, frame: Math.floor(i / sample) });
      }
    }

    if (y >= height - ball) {
      const landed = slotAt(x);
      frames.push([Math.round(x * 10) / 10, Math.round((height - ball) * 10) / 10]);
      return { seed, slot: landed, frames, hits, seconds: (i + 1) * step };
    }
  }
  return { seed, slot: -1, frames, hits, seconds: BOARD.maxSeconds };
}

// Primera trayectoria, a partir de la semilla recibida, que acaba en la casilla decidida.
export const MAX_DROP_SECONDS = 5.6;
export function findDrop(target, seed, covered = [], attempts = 4000) {
  for (let n = 0; n < attempts; n += 1) {
    const result = simulate((seed + n) >>> 0, covered);
    if (result.slot === target && result.seconds <= MAX_DROP_SECONDS) return result;
  }
  // Sin trayectoria natural (no debería pasar): caída recta a la casilla.
  const slot = SLOTS[target];
  const center = (slot.from + slot.to) / 2;
  const frames = [];
  for (let i = 0; i <= 60; i += 1) frames.push([500 + (center - 500) * i / 60, 70 + (BOARD.height - BOARD.ball - 70) * (i / 60) ** 2]);
  return { seed, slot: target, frames, hits: [], seconds: 1, fallback: true };
}

export const FRAME_SECONDS = BOARD.step * 4;
