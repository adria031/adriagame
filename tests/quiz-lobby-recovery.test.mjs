import assert from 'node:assert/strict';
import test from 'node:test';
import { readPlayerRoom } from '../src/features/lobby/gameSession.js';

test('recupera al jugador si Adivínalo arranca durante la lectura de la sala', async () => {
  const recovered = { room: { id: 'room', status: 'playing' }, player: { id: 'player' } };
  const expected = [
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
