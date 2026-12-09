import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import test from 'node:test';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';
import { ACCESSORIES, CHARACTERS } from '../src/features/characters/catalog.js';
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

  async function roomWithPlayers(size, withCharacters = false) {
    const host = await identity();
    const { room } = await rpc(host, 'ensure_host_room');
    const phones = [];
    for (let i = 0; i < size; i += 1) {
      const user = await identity();
      const name = 'Jugador ' + (i + 1);
      const { player } = withCharacters
        ? await rpc(user, 'choose_room_character', [room.code, name, CHARACTERS[i].id, 'crown'])
        : await rpc(user, 'join_room', [room.code, name, 'nube']);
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

  await migrate('20261208040000_ritmo_concurso');
  await t.test('la migración de concurso conserva la partida histórica y su formato', async () => {
    const { view } = await matchTools(legacy);
    const { match } = await view();
    assert.equal(match.contest, false);
    assert.equal(match.phase, 'voting');
    assert.equal(match.duels.length, 3);
  });
  await migrate('20261208050000_personajes_reservas');
  await migrate('20261208060000_plato_escritura');
  for (const size of [1, 2, 3, 8, 17, 25]) {
    await t.test(`concurso completo: ${size} participantes, cinco preguntas y podio`, async () => {
      const session = await roomWithPlayers(size, true);
      const { view, expire, command } = await matchTools(session);
      const { phones, game } = session;
      const questions = new Set();
      let previousRanking;
      for (let round = 1; round <= 3; round += 1) {
        const answered = new Map(phones.map(({ id }) => [id, 0]));
        const perRound = (await db.query(`select id,player_a_id,player_b_id,question_id,answer_turn from public.duels
          where game_id=$1 and round_number=$2`, [game.id, round])).rows;
        for (const duel of perRound) {
          assert.notEqual(duel.player_a_id, duel.player_b_id);
          assert(!questions.has(duel.question_id));
          questions.add(duel.question_id);
        }
        let answerWindow = 0;
        while ((await view()).match.phase === 'answering') {
          const pending = await view();
          assert.equal(pending.match.contest, true);
          assert.equal(pending.match.all_answered, false);
          assert.equal(pending.match.my_question, undefined);
          const assignments = perRound.filter(duel => duel.answer_turn === pending.match.step);
          const authors = new Set(assignments.flatMap(duel => [duel.player_a_id, duel.player_b_id]));
          assert.deepEqual(pending.match.writing.activity, Object.fromEntries(phones.map(({ id }) =>
            [id, authors.has(id) ? 'pending' : 'neutral'])));
          const publicRank = ({ player_id, rank, points }) => ({ player_id, rank, points });
          assert.equal(pending.match.writing.standings.length, size);
          // Equal-score players do not have a guaranteed display order in SQL.
          // Compare stable identities and scores, not the incidental row sequence.
          const stable = rows => [...rows].sort((a,b) => a.player_id.localeCompare(b.player_id));
          assert.deepEqual(stable(pending.match.writing.standings), stable(previousRanking?.map(publicRank) ??
            phones.map(({ id }) => ({ player_id: id, rank: 1, points: 0 }))));
          assert(pending.participants.every(player => player.character_id && player.accessory_id === 'crown'));
          await command('advance', 'DEADLINE_NOT_REACHED');
          for (const { user, id } of phones) {
            const phoneMatch = (await view(user)).match;
            assert.equal(phoneMatch.writing, undefined);
            const own = phoneMatch.my_question;
            if (!own) continue;
            assert.equal(own.lines_required, round === 3 ? 3 : 1);
            const edits = round === 3 ? JSON.stringify(['Primer remate', 'Segundo remate', 'Tercer remate']) : 'Respuesta';
            if (round === 3) {
              await rpc(user, 'match_submit', [own.duel_id, 'answer', '["Solo uno"]'], 'INVALID_ANSWER');
            }
            await rpc(user, 'match_submit', [own.duel_id, 'answer', edits]);
            assert((await view(user)).match.my_question.submitted);
            assert((await rpc(user, 'match_submit', [own.duel_id, 'answer', edits])).replayed);
            answered.set(id, answered.get(id) + 1);
          }
          const completed = await view();
          assert(completed.match.all_answered);
          assert.deepEqual(completed.match.writing.activity, Object.fromEntries(phones.map(({ id }) =>
            [id, authors.has(id) ? 'complete' : 'neutral'])));
          assert.equal(matchHostControl(completed, 30000), 'advance');
          assert(!JSON.stringify(completed).includes('Primer remate'));
          if (round === 1 && answerWindow === 0) {
            const author = phones.find(({ id }) => authors.has(id));
            await rpc(author.user, 'heartbeat_player', [session.room.id]);
            assert((await view(author.user)).match.my_question.submitted);
            assert.deepEqual((await view()).match.writing, completed.match.writing);
          }
          await command('advance');
          answerWindow += 1;
          assert(answerWindow <= 3);
        }
        assert([...answered.values()].every(count => count === (round === 3 ? 1 : 2)));

        const seen = new Set();
        while ((await view()).match.phase !== 'round_result') {
          const intro = await view();
          assert.equal(intro.match.phase, 'question');
          const duelId = intro.match.duels[0].duel_id;
          assert(!seen.has(duelId));
          seen.add(duelId);
          const scheduled = perRound.find(duel => duel.id === duelId);
          const author = phones.find(phone => phone.id === scheduled.player_a_id);
          const eligible = phones.filter(phone => ![scheduled.player_a_id, scheduled.player_b_id].includes(phone.id));
          assert.deepEqual((await view(author.user)).match.duels[0].options, []);
          await expire();
          await command('advance');
          for (const letter of ['A', 'B']) {
            const lines = round === 3 ? 3 : 1;
            for (let count = 1; count <= lines; count += 1) {
              const snapshot = await view();
              const option = snapshot.match.duels[0].options.at(-1);
              assert.equal(option.option, letter);
              assert.equal(option.author_name, undefined);
              assert.equal(option.votes, undefined);
              if (round === 3) assert.equal(option.lines.length, count);
              assert.deepEqual((await view(author.user)).match.duels[0].options, snapshot.match.duels[0].options);
              await expire();
              await command('advance');
            }
          }
          const tie = round === 3 && eligible.length > 2 && seen.size === 1;
          if (eligible.length) {
            const vote = await view();
            assert.equal(vote.match.phase, 'voting');
            assert.equal(vote.match.writing, undefined);
            for (const duel of vote.match.duels) {
              assert(duel.my_vote == null);
              assert(duel.options.every(option => option.author_name === undefined && option.votes === undefined));
            }
            await rpc(author.user, 'match_submit', [duelId, 'vote', 'A'], 'NOT_ELIGIBLE_TO_VOTE');
            if (tie) {
              await rpc(eligible[0].user, 'match_submit', [duelId, 'vote', 'A']);
              await rpc(eligible[1].user, 'match_submit', [duelId, 'vote', 'B']);
              assert.equal((await view()).match.all_voted, false);
              await expire();
            } else {
              for (const phone of eligible) await rpc(phone.user, 'match_submit', [duelId, 'vote', 'A']);
              assert((await view()).match.all_voted);
            }
            await command('advance');
          }
          const result = await view();
          assert.equal(result.match.phase, 'reveal');
          const options = result.match.duels[0].options;
          assert.equal(options.reduce((sum, option) => sum + option.votes, 0), tie ? 2 : eligible.length);
          if (tie) assert.equal(result.match.duels[0].outcome, 'tie');
          for (const option of options) {
            const wins = eligible.length && option.option === 'A';
            assert.equal(option.points, option.is_house ? 0 : (tie ? 500 : wins ? 1000 : 0) * round);
          }
          await command('advance');
        }
        assert.equal(seen.size, perRound.length);
        const result = (await view()).match;
        const { ranking, previous_ranks: previousRanks } = result;
        assert.equal(ranking.length, size);
        assert.equal(ranking[0].rank, 1);
        assert.deepEqual(previousRanks, previousRanking &&
          Object.fromEntries(previousRanking.map(row => [row.player_id, row.rank])));
        previousRanking = ranking;
        await command('advance');
      }
      const final = await view();
      assert.equal(final.match.phase, 'finished');
      for (const row of final.match.ranking) {
        assert.equal(row.rank, 1 + final.match.ranking.filter(other => other.points > row.points).length);
      }
    });
  }


  await t.test('catálogo, reservas exclusivas y recuperación de personajes', async () => {
    const host = await identity();
    const { room } = await rpc(host, 'ensure_host_room');
    const first = await identity();
    const second = await identity();
    const third = await identity();
    const picker = (user = first) => rpc(user, 'get_room_characters', [room.code]);
    const choose = (user, name, character, accessory = 'none', expected) =>
      rpc(user, 'choose_room_character', [room.code, name, character, accessory], expected);

    assert.equal((await rpc(first, 'get_joinable_room', [room.code])).room.character_selection, true);
    assert.deepEqual((await picker()).enabled, CHARACTERS.map(item => item.id).sort());
    assert.equal(new Set(CHARACTERS.map(({ id }) => id)).size, 25);
    assert.equal(new Set(CHARACTERS.map(({ hair, face, outfit }) => [hair, face, outfit].join('/'))).size, 25);
    const accessories = await db.query('select id from game_private.character_accessories order by id');
    assert.deepEqual(accessories.rows.map(item => item.id), ACCESSORIES.map(item => item.id).sort());
    await choose(first, 'Ana', 'desconocido', 'none', 'INVALID_CHARACTER');
    await choose(first, 'Ana', 'alba', 'desconocido', 'INVALID_ACCESSORY');
    const { player } = await choose(first, 'Ana', 'alba', 'glasses');
    await choose(second, 'Blas', 'alba', 'hat', 'CHARACTER_TAKEN');
    const opponentView = (await picker(second)).reservations[0];
    assert.deepEqual(opponentView, { character_id: 'alba', display_name: 'Ana', mine: false });
    assert.equal((await picker()).reservations[0].mine, true);

    await rpc(first, 'heartbeat_player', [room.id]);
    assert.equal((await rpc(first, 'get_my_player', [room.id])).player.id, player.id);
    assert.equal((await choose(first, 'Ana', 'alba', 'bow')).player.accessory_id, 'bow');
    assert.equal((await rpc(first, 'get_my_player', [room.id])).player.accessory_id, 'bow');

    await db.query("update public.players set last_seen_at=clock_timestamp()-interval '11 minutes' where id=$1", [player.id]);
    assert.deepEqual((await picker(second)).reservations, []);
    const reassigned = await choose(second, 'Blas', 'alba', 'hat');
    await choose(first, 'Ana', 'alba', 'glasses', 'CHARACTER_TAKEN');
    assert.equal((await choose(first, 'Ana', 'basilio')).player.id, player.id);
    await rpc(host, 'remove_player', [room.id, reassigned.player.id]);
    await choose(second, 'Blas', 'cecilia', 'none', 'PLAYER_REMOVED');
    const newOwner = await choose(third, 'Cris', 'alba', 'hat');
    for (const { id, name } of CHARACTERS.slice(2)) await choose(await identity(), name, id, 'crown');
    const full = await picker();
    assert.equal(full.reservations.length, 25);
    assert.equal(new Set(full.reservations.map(item => item.character_id)).size, 25);
    await choose(await identity(), 'Sin plaza', 'alba', 'none', 'CHARACTER_TAKEN');
    assert.equal((await rpc(host, 'list_room_players', [room.id])).players.length, 25);

    // Database-level protection still rejects duplicates outside the RPC.
    await assert.rejects(db.query('update public.players set character_id=$1 where id=$2',
      ['alba', player.id]), { code: '23505' });
    const { game } = await rpc(host, 'start_game', [room.id]);
    await rpc(host, 'match_command', [game.id, 'start', game.phase_version]);
    await choose(third, 'Cris', 'alba', 'bow', 'ROOM_CLOSED');
    await db.query("update public.players set last_seen_at=clock_timestamp()-interval '11 minutes' where id=$1", [newOwner.player.id]);
    await rpc(third, 'heartbeat_player', [room.id]);
    const recovered = await rpc(third, 'get_match_view', [room.code]);
    assert.equal(recovered.me.character_id, 'alba');
    assert.equal(recovered.me.accessory_id, 'hat');
    assert.equal(recovered.participants.length, 25);
    const hostGame = await rpc(host, 'get_match_view', [room.code]);
    assert.equal(hostGame.participants.find(row => row.player_id === newOwner.player.id).accessory_id, 'hat');
    await rpc(first, 'get_room_characters', [room.code], 'ROOM_CLOSED');

    // Legacy profiles and readers remain valid after the additive migration.
    const { room: legacyRoom } = await rpc(await identity(), 'ensure_host_room');
    const oldPhone = await identity();
    const oldJoin = await rpc(oldPhone, 'join_room', [legacyRoom.code, 'Perfil anterior', 'chispa']);
    const oldRecord = await rpc(oldPhone, 'get_my_player', [legacyRoom.id]);
    assert.equal(oldRecord.player.id, oldJoin.player.id);
    assert.equal(oldRecord.player.avatar_id, 'chispa');
    assert.equal(oldRecord.player.character_id, null);
    await rpc(host, 'close_room', [room.id]);
    await rpc(first, 'get_room_characters', [room.code], 'ROOM_CLOSED');
  });

  await t.test('la votación final continúa en la misma sala o finaliza sin crear otra partida', async () => {
    const names = [
      '20261208090000_podio_empates_helper', '20261208091000_historial_aislado_partidas',
      '20261208092000_archivado_automatico', '20261208093000_votacion_postpodio',
      '20261208094000_votacion_postpodio_rpc', '20261208095000_campeonatos_series',
      '20261208100000_partida_actual_multi', '20261208101000_continuar_partidas_rpc',
      '20261208102000_clasificacion_campeonato_rpc', '20261208102500_preguntas_revancha',
      '20261208103000_desempate_votacion_final',
    ];
    for (const migration of names) await migrate(migration);

    for (const choice of ['rematch', 'championship', 'finish']) {
      const {room, game, host, phones: [phone]} = await roomWithPlayers(1, true);
      // Start from the completed phase to exercise the real closing and continuation RPCs.
      await db.query("update public.match_runs set phase='finished' where game_id=$1", [game.id]);
      await rpc(host, 'postgame_ballot_open', [game.id]);
      await rpc(phone.user, 'postgame_ballot_cast', [game.id, choice]);
      const ballot = await rpc(host, 'postgame_ballot_view', [game.id]);
      assert.equal(ballot.status, 'resolved');
      assert.equal(ballot.winner, choice);

      if (choice === 'finish') {
        await rpc(host, 'postgame_continue', [game.id], 'INVALID_PHASE');
        continue;
      }

      await rpc(phone.user, 'postgame_continue', [game.id], 'NOT_AUTHORIZED');
      const started = await rpc(host, 'postgame_continue', [game.id]);
      assert.notEqual(started.game_id, game.id);
      assert.equal(started.mode, choice);
      const replay = await rpc(host, 'postgame_continue', [game.id]);
      assert.equal(replay.game_id, started.game_id);
      assert.equal(replay.applied, false);
      const active = await rpc(phone.user, 'get_match_view', [room.code]);
      assert.equal(active.game.id, started.game_id);
      assert.equal(active.me.player_id, phone.id);
      assert.equal(active.me.character_id, 'alba');
      if (choice === 'championship') {
        assert.equal((await rpc(host, 'championship_view', [started.game_id])).game_number, 2);
      }
    }
  });

  await t.test('Adivínalo con cuatro móviles: 15 preguntas, recuperación, revancha y cambio de modo', async () => {
    const files = readdirSync(new URL('../supabase/migrations/', import.meta.url)).filter(name => /^(?:2026120810[4-9][05]00_podio.*|.*_adivinalo_.*)\.sql$/.test(name)).sort();
    for (const file of files) await migrate(file.slice(0, -4));
    await db.exec(readFileSync(new URL('../supabase/tests/adivinalo_scoring.sql', import.meta.url), 'utf8'));
    const host = await identity();
    const outsider = await identity();
    const {room} = await rpc(host, 'ensure_host_room');
    const phones = [];
    for (const [index, character] of CHARACTERS.slice(0, 4).entries()) {
      const user = await identity();
      const {player} = await rpc(user, 'choose_room_character', [room.code, 'Quiz ' + index, character.id, 'glasses']);
      phones.push({user, player});
    }
    const raw = async (user, fn, args=[]) => {
      await db.query("select set_config('request.jwt.claim.sub',$1,false)", [user]);
      await db.exec('set role authenticated');
      try {
        return (await db.query('select public.' + fn + '(' + args.map((_, i) => '$' + (i + 1)).join(',') + ') value', args)).rows[0].value;
      } finally { await db.exec('reset role'); }
    };
    const game = await raw(host, 'quiz_start', [room.id]);
    const state = (user=host) => raw(user, 'quiz_state', [room.id]);
    const tick = async () => {
      await db.query("update game_private.quiz_matches set phase_deadline=clock_timestamp()-interval '1 second' where id=$1", [game]);
      return raw(host, 'quiz_tick', [game]);
    };
    await assert.rejects(() => state(outsider), /ROOM_ACCESS_DENIED/);
    assert.equal(await raw(outsider, 'quiz_recover', [room.code]), null);
    await rpc(phones[0].user, 'get_game_view', [room.code], 'NOT_AUTHORIZED');
    const types = new Set();
    for (let position=1;position<=15;position++) {
      if ((await state()).phase==='round_intro') await tick();
      assert.equal((await state()).question.solution,null);
      await tick();
      const {rows:[q]} = await db.query(`select q.type, a.solution from game_private.quiz_schedule s
        join public.quiz_questions q on q.id=s.question_id join game_private.quiz_answers a on a.question_id=q.id
        where s.match_id=$1 and s.position=$2`,[game,position]);
      types.add(q.type);
      assert.equal((await state(phones[0].user)).question.solution,null);
      for (const [index, {user}] of phones.entries()) {
        const answer=q.type==='number' ? (index%2?q.solution-1:q.solution+1)
          : q.type==='order'&&index===3 ? [...q.solution.slice(0,2),q.solution[3],q.solution[2]] : q.solution;
        await raw(user,'quiz_submit_answer',[game,position,JSON.stringify(answer)]);
        if(index===0) {
          await assert.rejects(() => raw(user,'quiz_submit_answer',[game,position,JSON.stringify(answer)]),/ALREADY_ANSWERED/);
          const recovered=await raw(user,'quiz_recover',[room.code]);
          assert.equal(recovered.player.character_id,'alba');
          assert.equal((await state(user)).players[0].answered,true);
        }
      }
      assert.equal(await raw(host,'quiz_tick',[game]),'reveal');
      const revealed=await state();
      assert.deepEqual(revealed.question.solution,q.solution);
      if(q.type==='number') assert(revealed.players.every(p=>p.correct));
      if(q.type==='order') assert.equal(revealed.players.find(p=>p.id===phones[3].player.id).awarded_points,0);
      await tick();
      if(position%5===0) await tick();
    }
    assert.equal(types.size,4);
    assert.equal((await state()).phase,'finished');
    assert.equal((await rpc(host,'ensure_host_room')).room.code,room.code);
    await rpc(host,'heartbeat_host',[room.id]);
    await rpc(phones[0].user,'heartbeat_player',[room.id]);
    assert((await state()).championship.every(row=>row.matches===1));
    const rematch=await raw(host,'quiz_start',[room.id]);
    assert.notEqual(rematch,game);
    const overlap=await db.query(`select count(*)::int as n from game_private.quiz_schedule a
      join game_private.quiz_schedule b using(question_id) where a.match_id=$1 and b.match_id=$2`,[game,rematch]);
    assert.equal(overlap.rows[0].n,0);
    // Expire the response window in Postgres and keep a distinct round for the mode-switch check.
    await db.query("update game_private.quiz_matches set phase='answering',phase_deadline=now() where id=$1",[rematch]);
    await db.query("update game_private.quiz_schedule set opened_at=now()-interval '30 seconds',deadline=now()-interval '15 seconds' where match_id=$1 and position=1",[rematch]);
    await assert.rejects(() => raw(phones[0].user,'quiz_submit_answer',[rematch,1,'0']),/ANSWER_OUTSIDE_WINDOW/);
    await db.query("update game_private.quiz_matches set phase='finished' where id=$1",[rematch]);
    await db.query("update public.rooms set status='finished' where id=$1",[room.id]);
    await raw(host,'quiz_return_lobby',[room.id]);
    assert.equal(await state(),null);
    const {game: reply}=await rpc(host,'start_game',[room.id]);
    await rpc(host,'match_command',[reply.id,'start',reply.phase_version]);
    assert.equal(await state(),null);
    assert.equal(await raw(phones[0].user,'quiz_recover',[room.code]),null);
    const resumed=await rpc(phones[0].user,'get_match_view',[room.code]);
    assert.equal(resumed.game.id,reply.id);
    assert.equal(resumed.me.character_id,'alba');

    await migrate('20261209210400_shared_game_session');
    await rpc(outsider, 'leave_game_podium',[room.id,reply.id,false],'NOT_AUTHORIZED');
    await rpc(host, 'leave_game_podium',[room.id,reply.id,false],'INVALID_PHASE');
    // Keep an archived fixture and use the public transition to replay both modes.
    await db.query("update public.match_runs set phase='finished' where game_id=$1",[reply.id]);
    await db.query("update game_private.podium_tiebreaks set phase='resolved' where game_id=$1",[reply.id]);
    const tied = await rpc(host, 'podium_tie_view',[reply.id]);
    if (tied.required && tied.phase!=='resolved') {
      await rpc(host, 'podium_tie_open',[reply.id]);
      await db.query("update game_private.podium_tiebreaks set phase='resolved' where game_id=$1",[reply.id]);
    }
    await rpc(host,'leave_game_podium',[room.id,reply.id,false]);
    assert.equal((await rpc(host,'ensure_host_room')).room.code,room.code);
    const nextQuiz=await raw(host,'quiz_start',[room.id]);
    await rpc(phones[0].user,'get_match_view',[room.code],'NOT_AUTHORIZED');
    const quizProfile = (await raw(phones[0].user,'quiz_recover',[room.code])).player;
    assert.equal(quizProfile.character_id,'alba');
    assert.equal(quizProfile.accessory_id,'glasses');
    assert.equal((await state(phones[0].user)).players[0].accessory_id,'glasses');
    await rpc(host,'leave_game_podium',[room.id,reply.id,false],'INVALID_PHASE');
    await db.query("update game_private.quiz_matches set phase='finished' where id=$1",[nextQuiz]);
    await db.query("update public.rooms set status='finished' where id=$1",[room.id]);
    await rpc(host,'leave_game_podium',[room.id,nextQuiz,false]);
    const {game: newReply}=await rpc(host,'start_game',[room.id]);
    assert.notEqual(newReply.id,reply.id);
    await rpc(host,'match_command',[newReply.id,'start',newReply.phase_version]);
    assert.equal((await rpc(phones[0].user,'get_match_view',[room.code])).game.id,newReply.id);
    assert.equal((await rpc(phones[0].user,'get_match_view',[room.code])).me.character_id,'alba');
    assert.equal(await raw(phones[0].user,'quiz_recover',[room.code]),null);
    const championship=await rpc(host,'respondelo_room_championship',[room.id]);
    assert.equal(championship.ranking.length,4);
    assert(championship.ranking.every(entry => entry.points===0), 'Quiz scores must stay out of Respóndelo');
  });

});
