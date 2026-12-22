import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import test from 'node:test';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';
import { CHARACTERS } from '../src/features/characters/catalog.js';

async function database() {
  const db = new PGlite({ extensions: { pgcrypto } });
  const root = new URL('../', import.meta.url);
  await db.exec(readFileSync(new URL('scripts/entorno-aislado/bootstrap.sql', root), 'utf8'));
  const order = readFileSync(new URL('scripts/entorno-aislado/order.txt', root), 'utf8').split('\n').filter(Boolean);
  for (const file of order) await db.exec(readFileSync(new URL('supabase/migrations/' + file, root), 'utf8'));
  return db;
}

async function setup(db, size) {
  async function identity() {
    const id = randomUUID();
    await db.query('insert into auth.users(id) values ($1)', [id]);
    return id;
  }
  async function call(user, fn, args = []) {
    await db.query("select set_config('request.jwt.claim.sub',$1,false)", [user]);
    await db.exec('set role authenticated');
    try {
      return (await db.query('select public.' + fn + '(' + args.map((_, i) => '$' + (i + 1)).join(',') + ') as value', args)).rows[0].value;
    } finally {
      await db.exec('reset role');
    }
  }
  const host = await identity();
  const { data: { room } } = await call(host, 'ensure_host_room');
  const phones = [];
  for (let i = 0; i < size; i += 1) {
    const user = await identity();
    const { data: { player } } = await call(user, 'choose_room_character', [room.code, 'Jugador ' + (i + 1), CHARACTERS[i % CHARACTERS.length].id, 'none']);
    phones.push({ user, id: player.id });
  }
  return { host, room, phones, call };
}

const fails = async (promise, code) => assert.match(String((await promise.then(() => null, error => error))?.message), new RegExp(code));

test('modo abuelo: un jugador lo activa y la sala da un 50 % más de tiempo para escribir, dibujar y votar', async () => {
  const db = await database();
  const { host, room, phones, call } = await setup(db, 3);
  await db.query('insert into auth.users(id) values ($1)', ['00000000-0000-0000-0000-0000000000bb']);
  await fails(call('00000000-0000-0000-0000-0000000000bb', 'set_slow_mode', [room.id, true]), 'SLOW_MODE_ACCESS_DENIED');
  assert.equal((await call(host, 'room_slow_mode', [room.id])).factor, 1);
  // Sin modo abuelo, los tiempos de siempre.
  await call(host, 'lie_start', [room.id]);
  let { rows: [lie] } = await db.query('select timings from game_private.lie_matches order by created_at desc limit 1');
  assert.equal(lie.timings.write, 45);
  // Lo activa un jugador en la sala de espera (y otro móvil lo ve).
  await db.query("update public.rooms set status = 'lobby', active_mode = null");
  assert.equal(await call(phones[1].user, 'set_slow_mode', [room.id, true]), true);
  assert.equal(await call(phones[1].user, 'set_slow_mode', [room.id, true]), true);
  const state = await call(phones[0].user, 'room_slow_mode', [room.id]);
  assert.equal(state.factor, 1.5);
  assert.deepEqual(state.players, ['Jugador 2']);
  await call(host, 'sketch_start', [room.id]);
  const { rows: [sketch] } = await db.query('select timings from game_private.sketch_matches order by created_at desc limit 1');
  assert.equal(sketch.timings.draw, 90);
  assert.equal(sketch.timings.vote, 22.5);
  assert.equal(sketch.timings.reveal, 7, 'la revelación no cambia');
  // Si se va de la sala (eliminado), deja de contar.
  await db.query("update public.players set status = 'removed' where id = $1", [phones[1].id]);
  assert.equal((await call(host, 'room_slow_mode', [room.id])).factor, 1);
  await db.query("update public.players set status = 'active' where id = $1", [phones[1].id]);
  assert.equal(await call(phones[1].user, 'set_slow_mode', [room.id, false]), false);
  assert.equal((await call(host, 'room_slow_mode', [room.id])).factor, 1);
});
