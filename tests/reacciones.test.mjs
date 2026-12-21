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

test('reacciones: solo jugadores en partida, límite por jugador, y la tele las lee desde donde va', async () => {
  const db = await database();
  const { host, room, phones, call } = await setup(db, 3);
  // Sala en espera: no se puede reaccionar.
  await fails(call(phones[0].user, 'react', [room.id, 'risa']), 'REACTION_ACCESS_DENIED');
  await call(host, 'sketch_start', [room.id]);
  const start = await call(host, 'reactions_since', [room.id, null]);
  assert.deepEqual(start.items, []);
  // Tipo no válido y alguien de fuera de la sala.
  await fails(call(phones[0].user, 'react', [room.id, 'caca']), 'REACTION_INVALID');
  await db.query('insert into auth.users(id) values ($1)', ['00000000-0000-0000-0000-0000000000aa']);
  await fails(call('00000000-0000-0000-0000-0000000000aa', 'react', [room.id, 'risa']), 'REACTION_ACCESS_DENIED');
  // Tres seguidas valen; la cuarta en menos de 2 s se ignora.
  assert.equal(await call(phones[0].user, 'react', [room.id, 'risa']), true);
  assert.equal(await call(phones[0].user, 'react', [room.id, 'fuego']), true);
  assert.equal(await call(phones[0].user, 'react', [room.id, 'corazon']), true);
  assert.equal(await call(phones[0].user, 'react', [room.id, 'tomate']), false);
  assert.equal(await call(phones[1].user, 'react', [room.id, 'tomate']), true);
  // Solo el anfitrión lee las reacciones.
  await fails(call(phones[0].user, 'reactions_since', [room.id, start.last]), 'REACTION_ACCESS_DENIED');
  const feed = await call(host, 'reactions_since', [room.id, start.last]);
  assert.deepEqual(feed.items.map(item => item.kind), ['risa', 'fuego', 'corazon', 'tomate']);
  assert.equal(feed.items[3].player_id, phones[1].id);
  assert.ok(feed.items[0].character_id);
  const again = await call(host, 'reactions_since', [room.id, feed.last]);
  assert.deepEqual(again.items, []);
  // Pasados 2 s el jugador puede volver a reaccionar; las de hace más de un minuto se borran.
  await db.query("update game_private.reactions set created_at = created_at - interval '2 minutes'");
  assert.equal(await call(phones[0].user, 'react', [room.id, 'tomate']), true);
  const { rows: [{ n }] } = await db.query('select count(*)::int n from game_private.reactions');
  assert.equal(n, 1);
});
