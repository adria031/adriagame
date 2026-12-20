import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import test from 'node:test';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';
import { CHARACTERS } from '../src/features/characters/catalog.js';

// Base de datos completa (todas las migraciones en el orden de producción), como en fiesta.test.mjs.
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
      const sql = 'select public.' + fn + '(' + args.map((_, i) => '$' + (i + 1)).join(',') + ') as value';
      return (await db.query(sql, args)).rows[0].value;
    } finally {
      await db.exec('reset role');
    }
  }
  const host = await identity();
  const { data: { room } } = await call(host, 'ensure_host_room');
  const phones = [];
  for (let i = 0; i < size; i += 1) {
    const user = await identity();
    const { data: { player } } = await call(user, 'choose_room_character', [room.code, 'Jugador ' + (i + 1), CHARACTERS[i].id, 'none']);
    phones.push({ user, id: player.id });
  }
  return { host, room, phones, call };
}

test('el banco de Mentiroso tiene datos con un hueco, su verdad y tres mentiras distintas', async () => {
  const sql = readFileSync(new URL('../supabase/migrations/20261218110000_mentiroso_banco.sql', import.meta.url), 'utf8');
  const rows = [...sql.matchAll(/^  \('((?:[^']|'')+)', '((?:[^']|'')+)', array\[(.*?)\]::text\[\], array\[(.*?)\]::text\[\]\)/gm)];
  assert(rows.length >= 90, 'al menos 90 preguntas: ' + rows.length);
  for (const [, prompt, answer, , lies] of rows) {
    assert.equal(prompt.split('___').length, 2, prompt);
    const list = [...lies.matchAll(/'((?:[^']|'')+)'/g)].map(m => m[1].toLowerCase());
    assert.equal(new Set(list).size, 3, prompt);
    assert(!list.includes(answer.toLowerCase()), prompt);
  }
});

for (const size of [3, 4, 6, 10, 16]) test(size + ' jugadores: grupos de hasta 3 por pregunta, 4 opciones, los autores no votan y la 2.ª ronda vale doble', async () => {
  const db = await database();
  const { host, room, phones, call } = await setup(db, size);
  const state = who => call(who, 'lie_state', [room.id]);
  const byId = Object.fromEntries(phones.map(p => [p.id, p]));
  let match;
  const send = (who, v, kind, value) => call(who, 'lie_send', [match, v, kind, JSON.stringify(value)]);
  const expire = () => db.query("update game_private.lie_matches set deadline=clock_timestamp()-interval '1 second' where id=$1", [match]);
  const tick = async (advance = true) => {
    const v = await state(host);
    if (advance) await expire();
    return call(host, 'lie_tick', [match, v.version]);
  };

  match = await call(host, 'lie_start', [room.id]);
  const groups = Math.max(Math.min(4, size), Math.ceil(size / 3));
  const intro = await state(host);
  assert.deepEqual([intro.phase, intro.count, intro.rounds], ['intro', groups * 2, 2]);
  const rounds = (await db.query('select number, round, authors, prompt, answer from game_private.lie_rounds where match_id=$1 order by number', [match])).rows;
  assert.equal(rounds.length, groups * 2);
  assert.equal(new Set(rounds.map(r => r.prompt)).size, rounds.length);
  for (const round of [1, 2]) {
    const mine = rounds.filter(r => r.round === round);
    assert.equal(mine.length, groups);
    const everyone = mine.flatMap(r => r.authors).sort();
    assert.deepEqual(everyone, phones.map(p => p.id).sort(), 'cada jugador tiene una pregunta por ronda');
    assert(mine.every(r => r.authors.length >= 1 && r.authors.length <= 3), 'grupos de 1 a 3');
    assert(Math.max(...mine.map(r => r.authors.length)) - Math.min(...mine.map(r => r.authors.length)) <= 1, 'grupos equilibrados');
  }
  assert.equal((await call(phones[0].user, 'lie_recover', [room.code])).player.id, phones[0].id);
  assert.equal((await call(phones[0].user, 'heartbeat_player', [room.id])).ok, true);
  await tick();

  const totals = Object.fromEntries(phones.map(p => [p.id, 0]));
  for (const round of [1, 2]) {
    const write = await state(host);
    assert.equal(write.phase, 'write');
    assert.equal(write.round, round);
    assert.equal(write.prompt, undefined, 'la tele no enseña las preguntas mientras se escribe');
    assert.equal(write.answer, undefined);
    const questions = rounds.filter(r => r.round === round);
    for (const q of questions) {
      for (const [k, author] of q.authors.entries()) {
        const phone = byId[author];
        const view = await state(phone.user);
        // Quien escribe ve su pregunta y la verdad, para no escribirla.
        assert.deepEqual([view.prompt, view.answer], [q.prompt, q.answer]);
        await assert.rejects(send(phone.user, write.version, 'lie', q.answer.toUpperCase()), /LIE_IS_TRUTH/);
        // En los grupos de 2 o 3, los dos primeros escriben la misma mentira: sale una vez con los dos como autores.
        assert.equal(await send(phone.user, write.version, 'lie', 'Mentira ' + q.number + ' ' + (k === 1 ? 0 : k)), true);
      }
    }
    // Con todas las mentiras escritas, la tele pasa sola a votar.
    assert.equal(await tick(false), true);
    for (const q of questions) {
      const vote = await state(host);
      assert.deepEqual([vote.phase, vote.number], ['vote', q.number]);
      assert.equal(vote.prompt, q.prompt);
      assert.equal(vote.options.length, 4, 'siempre 4 opciones');
      assert(vote.options.every(o => !('truth' in o) && !('authors' in o)));
      assert.deepEqual(vote.players.filter(p => p.author).map(p => p.player_id).sort(), [...q.authors].sort());
      const options = (await db.query('select id, body, truth, house, authors from game_private.lie_options where match_id=$1 and number=$2', [match, q.number])).rows;
      const truth = options.find(o => o.truth);
      const playerLies = options.filter(o => !o.truth && !o.house);
      assert.equal(playerLies.length, Math.max(1, q.authors.length - 1), 'las mentiras iguales se juntan');
      if (q.authors.length > 1) assert.equal(playerLies.find(o => o.body === 'Mentira ' + q.number + ' 0').authors.length, 2);
      // Los autores no votan su pregunta.
      const author = byId[q.authors[0]];
      assert.equal((await state(author.user)).excluded, true);
      await openVote(db, match, true);
      await assert.rejects(send(author.user, vote.version, 'vote', truth.id), /LIE_VOTE_NOT_OPEN/);
      await openVote(db, match);
      await assert.rejects(send(author.user, vote.version, 'vote', truth.id), /LIE_OWN_QUESTION/);
      const voters = phones.filter(p => !q.authors.includes(p.id));
      const factor = round === 2 ? 2 : 1;
      for (const [k, voter] of voters.entries()) {
        const pick = k % 2 === 0 ? truth : (playerLies[k % playerLies.length] ?? truth);
        assert.equal(await send(voter.user, vote.version, 'vote', pick.id), true);
        if (!pick.truth) for (const id of pick.authors) totals[id] += 500 * factor;
      }
      await assert.rejects(send(voters[0].user, vote.version, 'vote', truth.id), /LIE_ALREADY_VOTED/);
      assert.equal(await tick(false), true, 'con todos los votos se revela');
      const reveal = await state(host);
      assert.equal(reveal.phase, 'reveal');
      assert.equal(reveal.answer, q.answer);
      for (const award of reveal.awards.filter(a => a.reason === 'truth')) {
        assert(award.points >= 950 * factor && award.points <= 1000 * factor, String(award.points));
        totals[award.player_id] += award.points;
      }
      assert.equal(reveal.awards.filter(a => a.reason === 'truth').length, Math.ceil(voters.length / 2));
      assert.deepEqual(Object.fromEntries(reveal.players.map(p => [p.player_id, p.points])), totals);
      await tick();
    }
    assert.equal((await state(host)).phase, 'scores');
    await tick();
  }
  const end = await state(host);
  assert.equal(end.phase, 'finished');
  assert.equal(end.ranking.length, size);
  assert.equal(end.championship.length, size);
  // Revancha: preguntas distintas a las de la primera partida.
  const again = await call(host, 'lie_start', [room.id]);
  const repeated = (await db.query(`select count(*)::int n from game_private.lie_rounds a join game_private.lie_rounds b
    on a.question_id=b.question_id where a.match_id=$1 and b.match_id=$2`, [match, again])).rows[0].n;
  assert.equal(repeated, 0);
});

// Abre la votación ya (sin los 2 s de lectura), o la deja en plena lectura.
async function openVote(db, match, reading = false) {
  await db.query(`update game_private.lie_matches set deadline=clock_timestamp()+interval '${reading ? 21.9 : 20} seconds' where id=$1`, [match]);
}

test('si alguien no escribe, su pregunta se completa con mentiras de la casa y la ronda sigue al acabar el tiempo', async () => {
  const db = await database();
  const { host, room, phones, call } = await setup(db, 3);
  const match = await call(host, 'lie_start', [room.id]);
  const state = () => call(host, 'lie_state', [room.id]);
  const tick = async () => { const v = await state(); await db.query("update game_private.lie_matches set deadline=clock_timestamp()-interval '1 second' where id=$1", [match]); return call(host, 'lie_tick', [match, v.version]); };
  await tick();
  const v = await state();
  assert.equal(await call(phones[0].user, 'lie_send', [match, v.version, 'lie', JSON.stringify('Algo inventado')]), true);
  assert.equal(await call(host, 'lie_tick', [match, v.version]), false, 'faltan dos por escribir');
  await tick();
  const options = (await db.query('select number, count(*)::int n, count(*) filter (where house)::int house from game_private.lie_options where match_id=$1 group by 1 order by 1', [match])).rows;
  assert.equal(options.length, 3);
  assert(options.every(o => o.n === 4));
  assert.deepEqual(options.map(o => o.house).sort(), [2, 3, 3]);
});

test('Mentiroso necesita al menos 3 jugadores', async () => {
  const db = await database();
  const { host, room, call } = await setup(db, 2);
  await assert.rejects(call(host, 'lie_start', [room.id]), /LIE_PLAYER_COUNT/);
});
