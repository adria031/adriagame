import test from 'node:test';
import assert from 'node:assert/strict';
import { arenaSeats } from '../src/features/lobby/arenaSeats.js';

const entries = size => Array.from({length:size}, (_,i)=>({id:`p${i+1}`,seat_number:i+1}));
test('supports 1, 2, 3, 8, 17, 25 players without losing any', () => {
  for(const size of [1,2,3,8,17,25]) {
    const seats=arenaSeats(entries(size));
    assert.equal(seats.length,size);
    assert.equal(new Set(seats.map(s=>s.player.id)).size,size);
    assert.ok(seats.every(s=>s.tier>=0 && s.tier<=2));
  }
});
test('fills rows 8, 9, 8 in stable server seat order', () => {
  const shuffled=entries(25).reverse();
  const seats=arenaSeats(shuffled);
  assert.deepEqual([0,1,2].map(t=>seats.filter(s=>s.tier===t).length),[8,9,8]);
  assert.deepEqual(seats.map(s=>s.player.seat_number),Array.from({length:25},(_,i)=>i+1));
});
test('curves each tier symmetrically and keeps centered seats forward', () => {
  const seats=arenaSeats(entries(25));
  assert.equal(seats[0].arcOffset,seats[7].arcOffset);
  assert.equal(seats[8].arcOffset,seats[16].arcOffset);
  assert.equal(seats[12].arcOffset,0);
  assert.ok(seats[8].angle<0 && seats[16].angle>0);
});
test('does not mutate participant state', () => {
  const players=Object.freeze(entries(8).map(x=>Object.freeze(x)));
  assert.equal(arenaSeats(players).length,8);
  assert.equal(arenaSeats(null).length,0);
});

test('centers a single entrant in the first tier', () => {
  const [seat]=arenaSeats(entries(1));
  assert.equal(seat.angle,0);
  assert.equal(seat.arcOffset,0);
});
