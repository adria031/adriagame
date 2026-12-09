import assert from 'node:assert/strict';
import test from 'node:test';
import { findDrop, simulate, SLOTS, MAX_DROP_SECONDS, random } from '../src/features/fiesta/ballPhysics.js';

test('la caída es determinista: misma semilla, misma trayectoria', () => {
  for (const seed of [1, 42, 2147482999]) {
    assert.deepEqual(simulate(seed, [0]), simulate(seed, [0]));
  }
  const a = random(7), b = random(7);
  for (let i = 0; i < 50; i += 1) assert.equal(a(), b());
});

test('siempre hay una trayectoria natural a la casilla decidida, también con casillas tapadas', () => {
  const boards = [[], [0], [2], [4], [1], [3], [0, 2], [0, 4], [2, 4], [0, 1], [2, 3], [0, 1, 2], [0, 2, 3], [1, 2, 4], [0, 1, 2, 3], [1, 2, 3, 4], [0, 1, 3, 4]];
  for (const covered of boards) {
    for (let target = 0; target < SLOTS.length; target += 1) {
      if (covered.includes(target)) continue;
      for (const seed of [3, 9001, 123456789]) {
        const drop = findDrop(target, seed, covered);
        assert.equal(drop.fallback, undefined, `casilla ${target} con ${covered}`);
        assert.equal(drop.slot, target);
        assert(drop.seconds <= MAX_DROP_SECONDS);
        assert(drop.frames.length > 20);
        // La bola nunca termina dentro de una casilla tapada.
        assert(!covered.includes(drop.slot));
      }
    }
  }
});

test('la búsqueda empieza en la semilla recibida, igual en todas las pantallas', () => {
  const tv = findDrop(2, 5000, [0]);
  const phone = findDrop(2, 5000, [0]);
  assert.equal(tv.seed, phone.seed);
  assert(tv.seed >= 5000);
});
