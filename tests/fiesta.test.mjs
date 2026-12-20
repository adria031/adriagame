import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import test from 'node:test';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';
import { CHARACTERS } from '../src/features/characters/catalog.js';

// Base de datos completa: todas las migraciones del repositorio en el orden de producción,
// con Auth y Realtime simulados como en el entorno aislado.
async function database() {
  const db = new PGlite({ extensions: { pgcrypto } });
  const root = new URL('../', import.meta.url);
  await db.exec(readFileSync(new URL('scripts/entorno-aislado/bootstrap.sql', root), 'utf8'));
  const order = readFileSync(new URL('scripts/entorno-aislado/order.txt', root), 'utf8').split('\n').filter(Boolean);
  for (const file of order) await db.exec(readFileSync(new URL('supabase/migrations/' + file, root), 'utf8'));
  return db;
}

function tools(db) {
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
  async function rpc(user, fn, args = []) {
    const result = await call(user, fn, args);
    assert(result.ok, fn + ': ' + JSON.stringify(result));
    return result.data;
  }
  async function room(size) {
    const host = await identity();
    const { room } = await rpc(host, 'ensure_host_room');
    const phones = [];
    for (let i = 0; i < size; i += 1) {
      const user = await identity();
      const { player } = await rpc(user, 'choose_room_character', [room.code, 'Jugador ' + (i + 1), CHARACTERS[i].id, 'none']);
      phones.push({ user, id: player.id });
    }
    return { host, room, phones };
  }
  return { identity, call, rpc, room };
}

// Juega el minijuego en curso con los motores reales, venciendo los plazos para no esperar.
async function playStage(db, t, session, stage, style) {
  const { host, room, phones } = session;
  const swallow = promise => promise.catch(() => null);
  if (stage.mode === 'respondelo') {
    const game = stage.child_id;
    for (let k = 0; k < 400; k += 1) {
      const { rows: [run] } = await db.query(
        'select r.phase,r.step,r.active_duel_id,g.round_number,g.phase_version from public.match_runs r join public.games g on g.id=r.game_id where g.id=$1', [game]);
      if (run.phase === 'finished') return;
      if (run.phase === 'answering') {
        const { rows } = await db.query(`select d.id,d.round_number,p.user_id from public.duels d
          join public.players p on p.id in (d.player_a_id,d.player_b_id)
          where d.game_id=$1 and d.round_number=$2 and d.answer_turn=$3
            and not exists(select from public.answers a where a.duel_id=d.id and a.player_id=p.id)`, [game, run.round_number, run.step]);
        for (const row of rows) {
          const text = 'Ocurrencia ' + row.user_id.slice(0, 4) + ' ' + k;
          await t.call(row.user_id, 'match_submit', [row.id, 'answer', row.round_number === 3 ? JSON.stringify([text, text + ' bis', text + ' tris']) : text]);
        }
      }
      if (run.phase === 'voting' && run.active_duel_id) {
        for (const [index, phone] of phones.entries()) {
          await t.call(phone.user, 'match_submit', [run.active_duel_id, 'vote', style(index) ? 'A' : 'B']);
        }
      }
      await db.query("update public.games set phase_deadline=clock_timestamp()-interval '1 second' where id=$1 and phase_deadline is not null", [game]);
      await db.query("update public.duels set phase_started_at=least(phase_started_at,clock_timestamp()-interval '2 seconds'),phase_deadline=clock_timestamp()-interval '1 second' where game_id=$1 and status='answering'", [game]);
      await db.query(`update public.duel_voting v set opened_at=least(v.opened_at,clock_timestamp()-interval '2 seconds'),deadline=clock_timestamp()-interval '1 second' from public.duels d
        where d.id=v.duel_id and d.game_id=$1 and v.outcome is null and v.deadline is not null`, [game]);
      const version = (await db.query('select phase_version from public.games where id=$1', [game])).rows[0].phase_version;
      await t.call(host, 'match_command', [game, 'advance', version]);
    }
    assert.fail('Respóndelo no terminó');
  }
  if (stage.mode === 'adivinalo') {
    const match = stage.child_id;
    for (let k = 0; k < 200; k += 1) {
      const { rows: [m] } = await db.query('select phase,question_number from game_private.quiz_matches where id=$1', [match]);
      if (m.phase === 'finished') return;
      if (m.phase === 'answering') {
        const { rows: [q] } = await db.query(`select q.type,a.solution,q.options from game_private.quiz_schedule s
          join public.quiz_questions q on q.id=s.question_id join game_private.quiz_answers a on a.question_id=q.id
          where s.match_id=$1 and s.position=$2`, [match, m.question_number]);
        for (const [index, phone] of phones.entries()) {
          const right = style(index);
          let answer = q.solution;
          if (!right) {
            if (q.type === 'number') answer = q.solution * 7 + 13;
            else if (q.type === 'choice4') answer = (q.solution + 1) % 4;
            else if (q.type === 'truefalse') answer = !q.solution;
            else answer = [...q.solution].reverse();
          }
          await swallow(t.call(phone.user, 'quiz_submit_answer', [match, m.question_number, JSON.stringify(answer)]));
        }
      }
      await db.query("update game_private.quiz_matches set phase_deadline=clock_timestamp()-interval '1 second' where id=$1", [match]);
      await db.query("update game_private.quiz_schedule set opened_at=least(opened_at,clock_timestamp()-interval '2 seconds'),deadline=clock_timestamp()-interval '1 second' where match_id=$1 and revealed_at is null and deadline is not null", [match]);
      await swallow(t.call(host, 'quiz_tick', [match]));
    }
    assert.fail('Adivínalo no terminó');
  }
  if (stage.mode === 'dibujalo') {
    // Dibújalo: todos entregan sus dibujos y los demás votan cada duelo (los «buenos» votan A, el resto B).
    const match = stage.child_id;
    const stroke = [{ ink: 'negro', width: 'medio', erase: false, points: [[100, 100], [300, 300]] }];
    for (let k = 0; k < 400; k += 1) {
      const st = await t.call(host, 'sketch_state', [room.id]);
      if (!st || st.phase === 'finished') return;
      for (const [index, phone] of phones.entries()) {
        const pv = await t.call(phone.user, 'sketch_state', [room.id]);
        if (!pv) continue;
        if (st.phase === 'draw') for (const task of pv.tasks ?? []) if (!task.confirmed)
          await swallow(t.call(phone.user, 'sketch_send', [match, st.version, 'confirm', JSON.stringify({ number: task.number, strokes: stroke }), 2]));
        if (st.phase === 'vote' && !pv.excluded && !pv.voted)
          await swallow(t.call(phone.user, 'sketch_send', [match, st.version, 'vote', JSON.stringify(style(index) ? 'A' : 'B'), 1]));
      }
      await db.query("update game_private.sketch_matches set deadline=clock_timestamp()-interval '1 second' where id=$1", [match]);
      await swallow(t.call(host, 'sketch_tick', [match, st.version]));
    }
    assert.fail('Dibújalo no terminó');
  }
  // Mentiroso: cada uno escribe una mentira; unos encuentran la verdad y otros caen en mentiras ajenas.
  const match = stage.child_id;
  for (let k = 0; k < 400; k += 1) {
    const st = await t.call(host, 'lie_state', [room.id]);
    if (st.phase === 'finished') return;
    const v = st.version;
    if (st.phase === 'vote') await db.query("update game_private.lie_matches set deadline=clock_timestamp()+interval '20 seconds' where id=$1 and phase='vote'", [match]);
    for (const [index, phone] of phones.entries()) {
      const pv = await t.call(phone.user, 'lie_state', [room.id]);
      if (!pv) continue;
      if (st.phase === 'write' && pv.prompt && !pv.my_lie) {
        await swallow(t.call(phone.user, 'lie_send', [match, v, 'lie', JSON.stringify('Mentira ' + index + ' ' + st.round)]));
      } else if (st.phase === 'vote' && !pv.excluded && !pv.voted && pv.options?.length) {
        const { rows: [right] } = await db.query('select id from game_private.lie_options where match_id=$1 and number=$2 and truth', [match, st.number]);
        // Los que fallan caen en una mentira de otro jugador (no en una de la casa).
        const { rows: lies } = await db.query('select id from game_private.lie_options where match_id=$1 and number=$2 and not truth and not house', [match, st.number]);
        const pick = style(index) ? pv.options.find(option => option.id === right.id)
          : pv.options.find(option => lies.some(lie => lie.id === option.id) && !option.mine) ?? pv.options.find(option => option.id !== right.id);
        await swallow(t.call(phone.user, 'lie_send', [match, v, 'vote', JSON.stringify(pick.id)]));
      }
    }
    await db.query("update game_private.lie_matches set deadline=clock_timestamp()-interval '1 second' where id=$1", [match]);
    await swallow(t.call(host, 'lie_tick', [match, v]));
  }
  assert.fail('Mentiroso no terminó');
}

// Recorre una Fiesta completa. force(ball) permite fijar el destino de una caída en las pruebas.
async function playFiesta(db, t, session, { force, onState, style = i => i % 2 === 0, voteFirst = true } = {}) {
  const { host, room, phones } = session;
  const seen = [];
  for (let k = 0; k < 400; k += 1) {
    const state = await t.call(host, 'fiesta_state', [room.id]);
    seen.push(state.phase);
    await onState?.(state);
    if (state.phase === 'finished') return { state, seen };
    if (state.phase === 'drop' && force) {
      const target = force(state);
      if (target && target !== state.ball.target) {
        const slot = ['respondelo', 'doble', 'adivinalo', 'mentiroso', 'rebote', 'dibujalo'].indexOf(target);
        await db.query("update game_private.fiesta_matches set ball=ball||jsonb_build_object('target',$2::text,'slot',$3::int) where id=$1", [state.id, target, slot]);
      }
    }
    if (state.phase === 'playing' && !state.stage.finished) {
      await playStage(db, t, session, state.stage, style);
    }
    if (state.phase === 'final_vote') {
      for (const [index, phone] of phones.entries()) {
        const mine = await t.call(phone.user, 'fiesta_state', [room.id]);
        if (!mine) continue;
        const options = mine.final.candidates.filter(candidate => !candidate.mine);
        if (!options.length) continue;
        const pick = voteFirst || index % 2 ? options[0] : options.at(-1);
        await t.call(phone.user, 'fiesta_send', [mine.id, mine.version, 'vote', pick.id]);
      }
    }
    await db.query("update game_private.fiesta_matches set deadline=clock_timestamp()-interval '1 second' where id=$1 and deadline is not null", [state.id]);
    await t.call(host, 'fiesta_tick', [state.id, state.version]);
  }
  assert.fail('La Fiesta no terminó');
}

test('La Gran Fiesta con los motores reales', async t => {
  const db = await database();
  t.after(() => db.close());
  const k = tools(db);

  await t.test('los modos sueltos siguen arrancando igual tras el enganche', async () => {
    const solo = await k.room(4);
    const { game } = await k.rpc(solo.host, 'start_game', [solo.room.id]);
    assert.equal(game.status, 'starting');
    const { rows: [g] } = await db.query('select fiesta_stage from public.games where id=$1', [game.id]);
    assert.equal(g.fiesta_stage, null);

    const quiz = await k.room(4);
    const quizMatch = await k.call(quiz.host, 'quiz_start', [quiz.room.id]);
    const { rows: [q] } = await db.query('select fiesta_stage,(select count(*)::int from game_private.quiz_participants where match_id=$1) n from game_private.quiz_matches where id=$1', [quizMatch]);
    assert.deepEqual(q, { fiesta_stage: null, n: 4 });

    const lie = await k.room(4);
    const lieMatch = await k.call(lie.host, 'lie_start', [lie.room.id]);
    const { rows: [d] } = await db.query('select phase,fiesta_stage,timings from game_private.lie_matches where id=$1', [lieMatch]);
    assert.equal(d.phase, 'intro');
    assert.equal(d.fiesta_stage, null);
    assert.equal(d.timings.write, 45);
  });

  await t.test('arranca desde 3 jugadores conectados, sin máximo, y solo desde la sala de espera', async () => {
    const few = await k.room(2);
    await assert.rejects(k.call(few.host, 'fiesta_start', [few.room.id, 'new']), /FIESTA_PLAYER_COUNT/);
    await assert.rejects(k.call(few.host, 'lie_start', [few.room.id]), /LIE_PLAYER_COUNT/);
    const many = await k.room(16);
    assert.ok(await k.call(many.host, 'lie_start', [many.room.id]));
    const { rows: [big] } = await db.query(`select (select count(*)::int from game_private.lie_players p where p.match_id = m.id) players,
      (select count(*)::int from game_private.lie_rounds r where r.match_id = m.id) rounds
      from game_private.lie_matches m where room_id = $1`, [many.room.id]);
    assert.deepEqual(big, { players: 16, rounds: 12 }, '16 jugadores: 6 grupos de 2-3 × 2 rondas');
    const ok = await k.room(4);
    await assert.rejects(k.call(ok.phones[0].user, 'fiesta_start', [ok.room.id, 'new']), /HOST_REQUIRED/);
    await k.call(ok.host, 'fiesta_start', [ok.room.id, 'new']);
    await assert.rejects(k.call(ok.host, 'fiesta_start', [ok.room.id, 'new']), /FIESTA_ACTIVE/);
    await assert.rejects(k.call(ok.host, 'quiz_start', [ok.room.id]), /ROOM_NOT_READY/);
    await assert.rejects(k.call(ok.host, 'lie_start', [ok.room.id]), /LIE_ROOM_NOT_READY/);
    assert.equal((await k.call(ok.host, 'start_game', [ok.room.id])).error.code, 'ROOM_CLOSED');
  });

  for (const size of [3, 4, 6, 8, 12, 16]) {
    await t.test(size + ' jugadores: tres minijuegos sin repetir, estrellas, final y premios', async () => {
      const session = await k.room(size);
      const { host, room, phones } = session;
      const outsider = await k.identity();
      await k.call(host, 'fiesta_start', [room.id, 'new']);
      assert.equal(await k.call(outsider, 'fiesta_state', [room.id]), null);
      let dropperChecked = false;
      let replayChecked = false;
      const { state, seen } = await playFiesta(db, k, session, {
        onState: async state => {
          if (state.phase === 'ball' && !dropperChecked) {
            dropperChecked = true;
            assert.equal(state.ball.slot, undefined, 'el destino no se revela antes de soltar');
            const dropper = phones.find(phone => phone.id === state.ball.dropper);
            const other = phones.find(phone => phone.id !== state.ball.dropper);
            await assert.rejects(k.call(other.user, 'fiesta_send', [state.id, state.version, 'drop', null]), /FIESTA_NOT_DROPPER/);
            assert.equal(await k.call(dropper.user, 'fiesta_send', [state.id, state.version, 'drop', null]), true);
            assert.equal(await k.call(dropper.user, 'fiesta_send', [state.id, state.version, 'drop', null]), true, 'repetir es inocuo');
          }
          if (state.phase === 'standings' && !replayChecked) {
            replayChecked = true;
            const before = (await db.query('select count(*)::int n, sum(stars)::int s from game_private.fiesta_stars where match_id=$1', [state.id])).rows[0];
            await db.query('select game_private.fiesta_award_stage($1,$2)', [state.id, state.stage_no]);
            assert.equal(await k.call(host, 'fiesta_tick', [state.id, state.version - 1]), false);
            const after = (await db.query('select count(*)::int n, sum(stars)::int s from game_private.fiesta_stars where match_id=$1', [state.id])).rows[0];
            assert.deepEqual(after, before, 'repetir no duplica estrellas');
            const phone = await k.call(phones[1].user, 'fiesta_state', [room.id]);
            assert.equal(phone.me, phones[1].id);
            assert.equal(phone.players.length, size);
          }
        },
      });
      assert.equal(state.phase, 'finished');
      const modes = state.stages.map(stage => stage.mode);
      assert.equal(new Set(modes).size, 4, 'cuatro juegos y ningún modo se repite');
      assert.equal(modes[3], 'respondelo', 'Respóndelo siempre cierra la noche');
      // La puntuación de Respóndelo en la Fiesta incluye sus 3 rondas (también la final, que vale doble).
      const { rows: resp } = await db.query(`select st.id, st.child_id from game_private.fiesta_stages st
        where st.match_id=$1 and st.mode='respondelo' and not st.skipped`, [state.id]);
      for (const stage of resp) {
        const { rows: [check] } = await db.query(`select
          (select coalesce(sum(points),0) from game_private.fiesta_stage_scores($1)) as stage,
          (select coalesce(sum(case when v.swapped then v.points_b else v.points_a end)
             + sum(case when d.player_b_id is null then 0 when v.swapped then v.points_a else v.points_b end),0)
           from public.duels d join public.duel_voting v on v.duel_id=d.id where d.game_id=$2) as all_rounds,
          (select max(round_number) from public.duels where game_id=$2) as rounds`, [stage.id, stage.child_id]);
        assert.equal(check.rounds, 3);
        assert.equal(Number(check.stage), Number(check.all_rounds));
      }
      assert(seen.includes('final_vote') && seen.includes('podium'));
      // Cuenta atrás al pulsar Jugar y «Cómo se juega» antes de cada uno de los tres juegos.
      const phases = seen.filter((phase, i) => phase !== seen[i - 1]);
      assert.deepEqual(phases.slice(0, 2), ['countdown', 'welcome']);
      assert.equal(phases.filter((phase, i) => phase === 'howto' && phases[i - 1] === 'announce' && phases[i + 1] === 'playing').length, 4);
      const { rows: stars } = await db.query(`select stage_no,array_agg(stars order by stars desc) s from game_private.fiesta_stars
        where match_id=$1 and stage_no<=4 group by stage_no order by 1`, [state.id]);
      assert.equal(stars.length, 4);
      for (const row of stars) {
        const factor = state.stages.find(stage => stage.stage_no === row.stage_no).doubled ? 2 : 1;
        assert.equal(row.s.length, size);
        assert.equal(row.s[0], 10 * factor, 'el ganador de cada minijuego suma 10 (20 con Doble o nada)');
        assert(row.s.every(value => [10, 8, 6, 5, 4, 3, 2, 1].map(x => x * factor).includes(value)));
      }
      const total = state.players.reduce((sum, player) => sum + player.stars, 0);
      const stored = (await db.query('select sum(stars)::int n from game_private.fiesta_stars where match_id=$1', [state.id])).rows[0].n;
      assert.equal(total, stored);
      assert.deepEqual(state.players.map(player => player.rank), [...state.players.map(player => player.rank)].sort((a, b) => a - b));
      const { rows: votes } = await db.query(`select v.voter_id,c.author_id from game_private.fiesta_final_votes v
        join game_private.fiesta_final_candidates c on c.id=v.candidate_id where v.match_id=$1`, [state.id]);
      assert(votes.length > 0);
      assert(votes.every(vote => vote.voter_id !== vote.author_id), 'nadie se vota a sí mismo');
      const { rows: [cats] } = await db.query('select final_categories from game_private.fiesta_matches where id=$1', [state.id]);
      assert.deepEqual(cats.final_categories, ['respuesta', 'dibujo', 'mentira', 'patinazo']);
      const kinds = state.awards.map(award => award.award);
      // Cuatro juegos: Picasso (Dibújalo), engaño (Mentiroso), cerebrito (Adivínalo) y payaso (Respóndelo).
      for (const award of ['picasso', 'engano', 'cerebrito', 'payaso']) assert(kinds.includes(award), 'premio ' + award);
      // La final vale como etapa 5: sus estrellas no se mezclan con las de los juegos.
      const { rows: [final] } = await db.query('select count(*)::int n from game_private.fiesta_stars where match_id=$1 and stage_no=5', [state.id]);
      assert(final.n > 0);
      assert(state.awards.length > 0);
      assert(state.awards.every(award => award.players.length > 0));
      const { rows: [room2] } = await db.query('select status,active_mode from public.rooms where id=$1', [room.id]);
      assert.deepEqual(room2, { status: 'playing', active_mode: 'fiesta' });
      // Revancha y campeonato.
      const second = await k.call(host, 'fiesta_start', [room.id, 'championship']);
      const { rows: [series] } = await db.query('select series_no from game_private.fiesta_matches where id=$1', [second]);
      assert.equal(series.series_no, 2);
      const fresh = await k.call(host, 'fiesta_state', [room.id]);
      assert.equal(fresh.players.reduce((sum, player) => sum + player.series_stars, 0), stored);
      await db.query("update game_private.fiesta_matches set phase='finished' where id=$1", [second]);
      const rematch = await k.call(host, 'fiesta_start', [room.id, 'rematch']);
      const rematched = await k.call(host, 'fiesta_state', [room.id]);
      assert.equal(rematched.opening_kind, 'rematch');
      assert.equal(rematched.series_no, 1);
      assert(rematched.players.every(player => player.series_stars === 0));
      await db.query("update game_private.fiesta_matches set phase='finished' where id=$1", [rematch]);
      assert.equal(await k.call(host, 'fiesta_leave', [room.id, rematch, false]), true);
      const { rows: [back] } = await db.query('select status,active_mode from public.rooms where id=$1', [room.id]);
      assert.deepEqual(back, { status: 'lobby', active_mode: null });
    });
  }

  await t.test('Doble o nada duplica el siguiente minijuego y Rebote no cambia las reglas', async () => {
    const session = await k.room(5);
    await k.call(session.host, 'fiesta_start', [session.room.id, 'new']);
    let drops = 0;
    const forced = ['doble', null, 'rebote', null, 'doble', null];
    const { state } = await playFiesta(db, k, session, {
      force: state => {
        const free = ['respondelo', 'adivinalo', 'mentiroso', 'dibujalo'].filter(mode => !state.stages.some(stage => stage.mode === mode));
        const wanted = state.ball.drop === 1 ? forced[drops++] : null;
        return wanted && !state.surprises.includes(wanted) ? wanted : free[0];
      },
    });
    const doubled = state.stages.filter(stage => stage.doubled);
    assert.equal(doubled.length, 1, 'como máximo un Doble o nada');
    assert.equal(doubled[0].stage_no, 1);
    const { rows: [top] } = await db.query('select max(stars)::int m from game_private.fiesta_stars where match_id=$1 and stage_no=1', [state.id]);
    assert.equal(top.m, 20);
    const { rows: [m] } = await db.query('select surprises from game_private.fiesta_matches where id=$1', [state.id]);
    assert.deepEqual(m.surprises.sort(), ['doble', 'rebote']);
  });

  await t.test('una recarga o desconexión no interrumpe la Fiesta y el ausente recibe la última posición', async () => {
    const session = await k.room(4);
    const { host, room, phones } = session;
    await k.call(host, 'fiesta_start', [room.id, 'new']);
    let removed = false;
    const { state } = await playFiesta(db, k, session, {
      onState: async state => {
        if (state.phase === 'announce' && state.stage_no === 2 && !removed) {
          removed = true;
          // Un jugador desaparece a mitad de Fiesta: no participa en el siguiente minijuego.
          await db.query("update public.players set status='removed' where id=$1", [phones[3].id]);
        }
      },
    });
    assert.equal(state.phase, 'finished');
    const { rows } = await db.query(`select s.stage_no,s.position,s.stars from game_private.fiesta_stars s
      where s.match_id=$1 and s.player_id=$2 and s.stage_no between 2 and 3 order by 1`, [state.id, phones[3].id]);
    const stage2 = state.stages.find(stage => stage.stage_no === 2);
    if (!stage2.skipped) assert.equal(rows[0].position, 4, 'el ausente recibe la última posición');
  });

  await t.test('los votos de la final se validan en el servidor', async () => {
    const session = await k.room(4);
    const { host, room, phones } = session;
    await k.call(host, 'fiesta_start', [room.id, 'new']);
    let checked = false;
    await playFiesta(db, k, session, {
      onState: async state => {
        if (state.phase === 'final_show' && !checked) {
          checked = true;
          const hidden = await k.call(host, 'fiesta_state', [room.id]);
          assert(hidden.final.candidates.every(candidate => candidate.author_id === undefined), 'autores ocultos');
          const own = (await db.query('select id,author_id from game_private.fiesta_final_candidates where match_id=$1 and category=$2 limit 1',
            [state.id, state.final.category])).rows[0];
          const author = phones.find(phone => phone.id === own.author_id);
          await assert.rejects(k.call(author.user, 'fiesta_send', [state.id, state.version, 'vote', own.id]), /FIESTA_VOTE_CLOSED|FIESTA_OWN_CANDIDATE/);
        }
        if (state.phase === 'final_vote') {
          const own = (await db.query('select id,author_id from game_private.fiesta_final_candidates where match_id=$1 and category=$2 limit 1',
            [state.id, state.final.category])).rows[0];
          const author = phones.find(phone => phone.id === own.author_id);
          await assert.rejects(k.call(author.user, 'fiesta_send', [state.id, state.version, 'vote', own.id]), /FIESTA_OWN_CANDIDATE/);
        }
        if (state.phase === 'final_reveal') {
          assert(state.final.candidates.every(candidate => candidate.author_id));
        }
      },
    });
    assert(checked);
  });
});
