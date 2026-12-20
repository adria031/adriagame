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

// En producción, Supabase carga safeupdate: un DELETE o UPDATE sin WHERE falla («DELETE requires a WHERE clause»).
// En local no pasa, así que se revisa el texto de todas las funciones del juego.
test('ninguna función hace DELETE ni UPDATE sin WHERE (en producción fallarían)', async () => {
  const db = await database();
  const { rows } = await db.query(`select p.oid::regprocedure::text as fn, pg_get_functiondef(p.oid) as def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public','game_private') and p.prokind = 'f'`);
  const bad = [];
  for (const { fn, def } of rows) {
    const body = def.replace(/--[^\n]*/g, '');
    for (const statement of body.split(';')) {
      const text = statement.replace(/\s+/g, ' ').trim().toLowerCase();
      const start = text.search(/\b(delete from|update [a-z_.]+ (?:[a-z_]+ )?set)\b/);
      if (start < 0) continue;
      const tail = text.slice(start);
      if (/^(delete from|update)/.test(tail) && !/\bwhere\b/.test(tail) && !/\bcurrent of\b/.test(tail)) bad.push(fn + ': ' + tail.slice(0, 80));
    }
  }
  assert.deepEqual(bad, []);
});

test('room_mode: la tele y los jugadores ven qué juego hay; un desconocido, nada', async () => {
  const db = await database();
  const ids = [];
  const identity = async () => { const id = randomUUID(); await db.query('insert into auth.users(id) values ($1)', [id]); ids.push(id); return id; };
  const call = async (user, fn, args = []) => {
    await db.query("select set_config('request.jwt.claim.sub',$1,false)", [user]);
    await db.exec('set role authenticated');
    try { return (await db.query('select public.' + fn + '(' + args.map((_, i) => '$' + (i + 1)).join(',') + ') as value', args)).rows[0].value; }
    finally { await db.exec('reset role'); }
  };
  const host = await identity();
  const { data: { room } } = await call(host, 'ensure_host_room');
  const phone = await identity();
  await call(phone, 'choose_room_character', [room.code, 'Ana', CHARACTERS[0].id, 'none']);
  const stranger = await identity();
  assert.deepEqual(await call(host, 'room_mode', [room.id]), { mode: null, status: 'lobby' });
  assert.deepEqual(await call(phone, 'room_mode', [room.id]), { mode: null, status: 'lobby' });
  assert.equal(await call(stranger, 'room_mode', [room.id]), null);
});
