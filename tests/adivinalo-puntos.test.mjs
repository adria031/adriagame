import assert from 'node:assert/strict';
import test from 'node:test';
import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';

test('en «Dedo rápido» todo el que acierta puntúa', async () => {
  const db = new PGlite();
  await db.exec('create role anon; create role authenticated;');
  for (const file of ['20261208220000_adivinalo_scoring', '20261216100000_adivinalo_todos_puntuan'])
    await db.exec(await readFile(new URL('../supabase/migrations/' + file + '.sql', import.meta.url), 'utf8'));
  const points = async (rank, correct = true) =>
    (await db.query('select game_private.quiz_base_points(2,$1,1000,15000,$2) p', [correct, rank])).rows[0].p;
  assert.deepEqual([await points(1), await points(2), await points(3), await points(4), await points(8)], [1000, 600, 300, 150, 150]);
  assert.equal(await points(1, false), 0);
});
