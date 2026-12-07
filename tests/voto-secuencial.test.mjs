import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import test from 'node:test';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';
import { matchHostControl } from '../src/features/match/matchSession.js';

const migrations = [
  '20261207_adria_multiplayer_foundation',
  '20261207_fase3a_inicio_y_recuperacion',
  '20261207_fase3b_duelo_de_respuestas',
  '20261207_aforo_libre',
  '20261208000000_fase3c_votacion_piloto',
  '20261208010000_fase3d_catalogo',
  '20261208020000_fase3d_motor',
  '20261208030000_fase3e_voto_secuencial',
];

test('RPC secuenciales en Postgres local, con identidades independientes', async t => {
  const db = new PGlite({ extensions: { pgcrypto } });
  t.after(() => db.close());
  // Stub the hosted Auth and Realtime infrastructure; execute the actual SQL
  // inside Postgres, including privileges, constraints and RPC bodies.
  await db.exec(`
    create role anon;
    create role authenticated;
    create schema auth;
    create schema realtime;
    create schema extensions;
    create extension pgcrypto with schema extensions;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable
      as $$select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid$$;
    create table realtime.messages (extension text);
    create function realtime.topic() returns text language sql stable as $$select null::text$$;
    create function realtime.send(jsonb,text,text,boolean) returns void language plpgsql as $$begin end$$;
  `);
  async function migrate(name) {
    await db.exec(readFileSync(new URL('../supabase/migrations/' + name + '.sql', import.meta.url), 'utf8'));
  }
  for (const name of migrations.slice(0, -1)) await migrate(name);

  async function identity() {
    const id = randomUUID();
    await db.query('insert into auth.users values ($1)', [id]);
    return id;
  }

  async function rpc(id, name, args = [], expected) {
    await db.query("select set_config('request.jwt.claim.sub',$1,false)", [id]);
    await db.exec('set role authenticated');
    let result;
    try {
      const sql = 'select public.' + name + '(' + args.map((_, i) => '$' + (i + 1)).join(',') + ') as result';
      result = (await db.query(sql, args)).rows[0].result;
    } finally {
      await db.exec('reset role');
    }
    if (expected) assert.equal(result.error?.code, expected, name);
    else assert(result.ok, name + ': ' + JSON.stringify(result));
    return result.data;
  }

  async function roomWithPlayers(size) {
    const host = await identity();
    const { room } = await rpc(host, 'ensure_host_room');
    const phones = [];
    for (let i = 0; i < size; i += 1) {
      const user = await identity();
      const { player } = await rpc(user, 'join_room', [room.code, 'Jugador ' + (i + 1), 'nube']);
      phones.push({ user, id: player.id });
    }
    const { game } = await rpc(host, 'start_game', [room.id]);
    await rpc(host, 'match_command', [game.id, 'start', game.phase_version]);
    return { host, room, game, phones };
  }

  const legacy = await roomWithPlayers(3);
  await migrate(migrations.at(-1));

  async function matchTools({ host, room, game, phones }) {
    const view = (id = host) => rpc(id, 'get_match_view', [room.code]);
    async function expire() {
      // Move both persisted clocks for the active answer window, maintaining
      // the invariant that a duel closes at or after its own deadline.
      await db.query("update public.games set phase_deadline=clock_timestamp()-interval '1 second' where id=$1", [game.id]);
      await db.query(`update public.duels d set phase_deadline=g.phase_deadline, phase_started_at=g.phase_deadline-interval '45 seconds'
        from public.games g join public.match_runs run on run.game_id=g.id
        where g.id=$1 and d.game_id=g.id and d.round_number=g.round_number
          and run.phase='answering' and d.answer_turn=run.step`, [game.id]);
    }
    const command = async (action, expected, version) =>
      rpc(host, 'match_command', [game.id, action, version ?? (await view()).game.phase_version], expected);
    async function answerRound() {
      while ((await view()).match.phase === 'answering') {
        for (const { user } of phones) {
          const question = (await view(user)).match.my_question;
          if (question) await rpc(user, 'match_submit', [question.duel_id, 'answer', 'Respuesta de ' + user]);
        }
        await expire();
        await command('advance');
      }
    }
    return { view, expire, command, answerRound };
  }

  await t.test('una partida iniciada antes de la migración conserva sus tandas', async () => {
    const { answerRound, view } = await matchTools(legacy);
    await answerRound();
    const { match } = await view();
    assert.equal(match.sequential, undefined);
    assert.equal(match.phase, 'voting');
    assert.equal(match.duels.length, 3);
  });

  for (const size of [1, 2, 3]) {
    await t.test(size + ' jugadores: pregunta, dos opciones, cierre y siguiente duelo', async () => {
      const session = await roomWithPlayers(size);
      const { phones, room } = session;
      const { view, expire, command, answerRound } = await matchTools(session);
      await answerRound();
      await rpc(await identity(), 'get_match_view', [room.code], 'NOT_AUTHORIZED');
      const duelIds = [];
      while ((await view()).match.phase !== 'round_result') {
        const question = await view();
        assert.equal(question.match.phase, 'question');
        const [duel] = question.match.duels;
        assert.equal(question.match.duels.length, 1);
        assert.deepEqual(duel.options, []);
        assert(!duelIds.includes(duel.duel_id));
        duelIds.push(duel.duel_id);
        for (const { user, id } of phones) {
          const { match } = await view(user);
          assert.deepEqual(match.duels[0], duel);
          const attempt = await db.query(
            'select $2::uuid in (player_a_id,player_b_id) as author from public.duels where id=$1',
            [duel.duel_id, id]);
          await rpc(user, 'match_submit', [duel.duel_id, 'vote', 'A'],
            attempt.rows[0].author ? 'NOT_ELIGIBLE_TO_VOTE' : 'INVALID_PHASE');
        }
        await command('advance', 'DEADLINE_NOT_REACHED');
        await expire();
        await command('advance');
        const optionA = (await view()).match;
        assert.equal(optionA.phase, 'option_a');
        assert.deepEqual(optionA.duels[0].options.map(option => option.option), ['A']);
        await expire();
        await command('advance');
        const optionB = (await view()).match;
        assert.equal(optionB.phase, 'option_b');
        assert.deepEqual(optionB.duels[0].options.map(option => option.option), ['A', 'B']);
        assert.deepEqual(optionB.duels[0].options[0], optionA.duels[0].options[0]);
        for (const option of optionB.duels[0].options) {
          assert.deepEqual(Object.keys(option).sort(), ['option', 'text']);
        }
        await expire();
        await command('advance');
        const opened = await view();
        if (size === 3) {
          assert.equal(opened.match.phase, 'voting');
          assert.equal(opened.match.all_voted, false);
          const elapsed = Date.parse(opened.game.phase_deadline) - Date.parse(opened.match.server_time);
          assert(elapsed > 44000 && elapsed <= 45000);
          await command('advance', 'DEADLINE_NOT_REACHED');
          const eligible = [];
          for (const { user } of phones) {
            const phone = await view(user);
            assert.equal(phone.match.all_voted, undefined);
            if (phone.match.duels[0].can_vote) eligible.push(user);
            else await rpc(user, 'match_submit', [duel.duel_id, 'vote', 'A'], 'NOT_ELIGIBLE_TO_VOTE');
          }
          assert(eligible.length > 0);
          const anotherDuel = await db.query(`select d.id,d.player_a_id,d.player_b_id from public.duels d
            where d.game_id=$1 and d.round_number=1 and d.id<>$2
              and not exists(select 1 from public.duel_voting v where v.duel_id=d.id) limit 1`,
            [session.game.id, duel.duel_id]);
          if (anotherDuel.rows.length) {
            const other = anotherDuel.rows[0];
            const otherVoter = phones.find(phone => ![other.player_a_id, other.player_b_id].includes(phone.id));
            await rpc(otherVoter.user, 'match_submit', [other.id, 'vote', 'A'], 'INVALID_PHASE');
          }
          if (duelIds.length === 2) {
            await expire();
            await rpc(eligible[0], 'match_submit', [duel.duel_id, 'vote', 'A'], 'VOTE_DEADLINE_PASSED');
          } else {
            await command('pause');
            await rpc(eligible[0], 'match_submit', [duel.duel_id, 'vote', 'A'], 'MATCH_PAUSED');
            await command('resume');
            const args = [duel.duel_id, 'vote', 'A'];
            await rpc(eligible[0], 'match_submit', args);
            assert((await rpc(eligible[0], 'match_submit', args)).replayed);
            await rpc(eligible[0], 'match_submit', [duel.duel_id, 'vote', 'B'], 'VOTE_ALREADY_CAST');
            assert.equal((await view(eligible[0])).match.duels[0].my_vote, 'A');
            assert.equal((await view()).match.all_voted, eligible.length === 1);
            for (const user of eligible.slice(1)) await rpc(user, 'match_submit', [duel.duel_id, 'vote', 'B']);
            const ready = await view();
            assert.equal(ready.match.all_voted, true);
            assert.equal(matchHostControl(ready, 30000), 'advance');
          }
          const version = (await view()).game.phase_version;
          assert((await command('advance', undefined, version)).applied);
          assert.equal((await command('advance', undefined, version)).applied, false);
        }
        const result = await view();
        assert.equal(result.match.phase, 'reveal');
        assert.equal(result.match.duels[0].duel_id, duel.duel_id);
        assert(result.match.duels[0].options.every(option => option.author_name && Number.isInteger(option.votes)));
        if (size < 3 || duelIds.length === 2) {
          assert.equal(result.match.duels[0].outcome, 'no_votes');
          assert(result.match.duels[0].options.every(option => option.votes === 0 && option.points === 0));
        }
        await command('advance');
      }
      assert.equal(duelIds.length, size === 3 ? 5 : 3);
    });
  }
});
