import assert from 'node:assert/strict';
import test from 'node:test';
import { readPlayerRoom } from '../src/features/lobby/gameSession.js';

test('recupera al jugador si Adivínalo arranca durante la lectura de la sala', async () => {
  const recovered = { room: { id: 'room', status: 'playing' }, player: { id: 'player' } };
  const expected = [
    ['fiesta_recover', null],
    ['quiz_recover', null],
    ['get_joinable_room', { ok: false, error: { code: 'ROOM_CLOSED' } }],
    ['quiz_recover', recovered],
  ];
  const client = {
    rpc(operation, parameters) {
      const [name, data] = expected.shift();
      assert.equal(operation, name);
      assert.deepEqual(parameters, { p_code: '123ABC' });
      return Object.assign(Promise.resolve({ data }), {
        abortSignal() { return this; },
      });
    },
  };
  assert.deepEqual(await readPlayerRoom(client, '123ABC'), recovered);
  assert.equal(expected.length, 0);
});

test('mantiene al jugador cuando el anfitrión vuelve al selector durante la recuperación', async () => {
  const room = { id: 'room', status: 'lobby' };
  const player = { id: 'player', status: 'active' };
  const expected = [
    ['fiesta_recover', null],
    ['quiz_recover', null],
    ['get_joinable_room', { ok: false, error: { code: 'ROOM_CLOSED' } }],
    ['quiz_recover', null],
    ['get_game_view', { ok: false, error: { code: 'ROOM_CLOSED' } }],
    ['quiz_recover', null],
    ['get_joinable_room', { ok: true, data: { room } }],
    ['get_my_player', { ok: true, data: { player } }],
  ];
  const client = {
    rpc(operation) {
      const [name, data] = expected.shift();
      assert.equal(operation, name);
      return Object.assign(Promise.resolve({ data }), {
        abortSignal() { return this; },
      });
    },
  };
  assert.deepEqual(await readPlayerRoom(client, '123ABC'), { room, player });
  assert.equal(expected.length, 0);
});

test('entre minijuegos de La Gran Fiesta, el móvil vuelve directamente a su Fiesta', async () => {
  const recovered = { room: { id: 'room', status: 'playing' }, player: { id: 'player', status: 'active' } };
  const calls = [];
  const client = {
    rpc(operation, parameters) {
      calls.push(operation);
      assert.deepEqual(parameters, { p_code: '123ABC' });
      return Object.assign(Promise.resolve({ data: operation === 'fiesta_recover' ? recovered : null }), {
        abortSignal() { return this; },
      });
    },
  };
  assert.deepEqual(await readPlayerRoom(client, '123ABC'), recovered);
  assert.deepEqual(calls, ['fiesta_recover']);
});
