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

const stroke = (x = 100) => [{ ink: 'negro', width: 'medio', erase: false, points: [[x, 100], [x + 50, 150]] }];

for (const size of [3, 4, 5, 9, 20]) test(size + ' jugadores: duelos 1 contra 1 dibujando lo mismo, votan los demás, 2.ª ronda doble', async () => {
  const db = await database();
  const { host, room, phones, call } = await setup(db, size);
  const byId = Object.fromEntries(phones.map(p => [p.id, p]));
  const state = who => call(who, 'sketch_state', [room.id]);
  let match;
  const send = (who, v, kind, value, revision = 1) => call(who, 'sketch_send', [match, v, kind, JSON.stringify(value), revision]);
  const tick = async (advance = true) => {
    const v = await state(host);
    if (advance) await db.query("update game_private.sketch_matches set deadline=clock_timestamp()-interval '1 second' where id=$1", [match]);
    return call(host, 'sketch_tick', [match, v.version]);
  };

  match = await call(host, 'sketch_start', [room.id]);
  const perRound = Math.ceil(size / 2);
  const intro = await state(host);
  assert.deepEqual([intro.phase, intro.count, intro.rounds], ['intro', perRound * 2, 2]);
  const duels = (await db.query('select number, round, word, player_a, player_b from game_private.sketch_duels where match_id=$1 order by number', [match])).rows;
  assert.equal(duels.length, perRound * 2);
  assert.equal(new Set(duels.map(d => d.word)).size, duels.length, 'cada duelo con su palabra');
  for (const round of [1, 2]) {
    const mine = duels.filter(d => d.round === round);
    const appearances = {};
    for (const d of mine) for (const id of [d.player_a, d.player_b]) appearances[id] = (appearances[id] ?? 0) + 1;
    assert.equal(Object.keys(appearances).length, size, 'todos dibujan en cada ronda');
    const twice = Object.values(appearances).filter(n => n === 2).length;
    assert.equal(twice, size % 2, 'con impares, solo uno dibuja dos veces');
  }
  assert.equal((await call(phones[0].user, 'sketch_recover', [room.code])).player.id, phones[0].id);
  assert.equal((await call(phones[0].user, 'heartbeat_player', [room.id])).ok, true);
  await tick();

  const totals = Object.fromEntries(phones.map(p => [p.id, 0]));
  for (const round of [1, 2]) {
    const draw = await state(host);
    assert.deepEqual([draw.phase, draw.round], ['draw', round]);
    assert.equal(draw.tasks, undefined, 'la tele no ve las palabras');
    const seconds = (Date.parse(draw.deadline) - Date.parse(draw.server_now)) / 1000;
    assert(Math.abs(seconds - (size % 2 ? 90 : 60)) < 2, 'tiempo de dibujo: ' + seconds);
    const roundDuels = duels.filter(d => d.round === round);
    for (const phone of phones) {
      const view = await state(phone.user);
      const expected = roundDuels.filter(d => d.player_a === phone.id || d.player_b === phone.id);
      assert.deepEqual(view.tasks.map(t => t.word), expected.map(d => d.word));
      // Un borrador y la entrega; el último del primer duelo no entrega: cuenta su borrador.
      for (const task of view.tasks) {
        assert.equal(await send(phone.user, draw.version, 'draft', { number: task.number, strokes: stroke(10) }, 1), true);
        const lazy = round === 1 && task.number === roundDuels[0].number && phone.id === roundDuels[0].player_b;
        if (!lazy) assert.equal(await send(phone.user, draw.version, 'confirm', { number: task.number, strokes: stroke(200) }, 2), true);
      }
    }
    await assert.rejects(send(phones[0].user, draw.version, 'confirm', { number: 999, strokes: stroke() }, 9), /SKETCH_ALREADY_SENT/);
    await assert.rejects(send(phones[0].user, draw.version, 'draft', { number: roundDuels[0].number, strokes: 'nada' }, 9), /SKETCH_INVALID_DRAWING/);
    // Ronda 1: falta una entrega, así que solo avanza al vencer el plazo. Ronda 2: avanza sola.
    if (round === 1) {
      assert.equal(await tick(false), false);
      await tick();
      const lazy = (await db.query('select body from game_private.sketch_drawings where match_id=$1 and number=$2 and side=$3', [match, roundDuels[0].number, 'B'])).rows[0];
      assert.deepEqual(lazy.body, stroke(10), 'sin entregar, cuenta el borrador');
    } else assert.equal(await tick(false), true);

    for (const duel of roundDuels) {
      const vote = await state(host);
      assert.deepEqual([vote.phase, vote.number, vote.word], ['vote', duel.number, duel.word]);
      assert.equal(vote.drawings.length, 2);
      assert(vote.drawings.every(d => !('player_id' in d)), 'mientras se vota no se sabe de quién es cada dibujo');
      const author = byId[duel.player_a];
      assert.equal((await state(author.user)).excluded, true);
      await assert.rejects(send(author.user, vote.version, 'vote', 'B'), /SKETCH_OWN_DUEL/);
      const voters = phones.filter(p => p.id !== duel.player_a && p.id !== duel.player_b);
      // Los votos van casi todos a A (si hay más de uno, uno vota B).
      for (const [k, voter] of voters.entries()) assert.equal(await send(voter.user, vote.version, 'vote', k === 1 ? 'B' : 'A'), true);
      await assert.rejects(send(voters[0].user, vote.version, 'vote', 'A'), /SKETCH_ALREADY_VOTED/);
      assert.equal(await tick(false), true, 'con todos los votos se revela');
      const reveal = await state(host);
      const factor = round === 2 ? 2 : 1;
      const total = voters.length, votesB = total > 1 ? 1 : 0, votesA = total - votesB;
      const expectA = Math.round(1000 * votesA / total) * factor + (votesB === 0 && total >= 2 ? 250 * factor : 0);
      const expectB = Math.round(1000 * votesB / total) * factor;
      const points = id => reveal.awards.filter(a => a.player_id === id).reduce((s, a) => s + a.points, 0);
      if (duel.player_a !== duel.player_b) {
        const awardsA = reveal.awards.filter(a => a.player_id === duel.player_a && a.reason === 'votes');
        assert.equal(awardsA.length, 1);
      }
      assert.equal(reveal.drawings.find(d => d.side === 'A').voters.length, votesA);
      totals[duel.player_a] += expectA;
      totals[duel.player_b] += expectB;
      assert(points(duel.player_a) >= 0);
      await tick();
    }
    assert.deepEqual(Object.fromEntries((await state(host)).players.map(p => [p.player_id, p.points])), totals);
    assert.equal((await state(host)).phase, 'scores');
    await tick();
  }
  const end = await state(host);
  assert.equal(end.phase, 'finished');
  assert.equal(end.ranking.length, size);
  const again = await call(host, 'sketch_start', [room.id]);
  const repeated = (await db.query(`select count(*)::int n from game_private.sketch_duels a join game_private.sketch_duels b
    on a.item_id=b.item_id where a.match_id=$1 and b.match_id=$2`, [match, again])).rows[0].n;
  assert.equal(repeated, 0, 'la revancha usa palabras nuevas');
});

test('Dibújalo necesita al menos 3 jugadores', async () => {
  const db = await database();
  const { host, room, call } = await setup(db, 2);
  await assert.rejects(call(host, 'sketch_start', [room.id]), /SKETCH_PLAYER_COUNT/);
});
