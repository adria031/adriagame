import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const migration = name => readFileSync(new URL('../supabase/migrations/' + name, import.meta.url), 'utf8');
const motor = migration('20261208020000_fase3d_motor.sql');
const seed = migration('20261208010000_fase3d_catalogo.sql');
const seedRows = seed.split('\n').filter(line => /^  \('3d-/.test(line));
const questionCount = 17 + seedRows.length;
const houseCount = 1 + seedRows.filter(line => !line.match(/null\)[,;]?$/)).length;

// Executable contract model for the reviewed SQL. Does not connect to a DB.
function plan(size, round) {
  if (size === 1) return [1, 2, 3].map(turn => ({ turn, a: 1, b: null }));
  const partial = [];
  const rests = [round % size + 1, (round + 1) % size + 1];
  for (const turn of [1, 2, 3]) {
    const bye = size % 2 ? [...rests, round][turn - 1] : null;
    const available = Array.from({ length: size }, (_, i) => i + 1)
      .filter(player => player !== bye)
      .sort((a, b) => (a + round + turn - 3) % size - (b + round + turn - 3) % size);
    for (let i = 0; i < available.length; i += 2) {
      partial.push({ turn, a: available[i], b: available[i + 1] });
    }
    if (turn === 3 && bye !== null) partial.push({ turn, a: bye, b: null });
  }
  if (size % 2) partial.push({ turn: 4, a: rests[0], b: rests[1] });
  return partial;
}

for (const size of [1, 2, 3, 8, 17, 25]) {
  test(`${size}: nueve preguntas, autores distintos, tandas de tres y catálogo suficiente`, () => {
    const questions = [];
    const houseOpponents = [];
    for (const round of [1, 2, 3]) {
      const appearances = new Map();
      const scheduled = new Set();
      const duels = plan(size, round).sort((a, b) => a.turn - b.turn || a.a - b.a);
      const houses = duels.filter(duel => duel.b === null);
      assert.equal(houses.length, size === 1 ? 3 : size % 2);
      houseOpponents.push(...houses.map(duel => duel.a));
      for (const { turn, a, b } of duels) {
        assert.notEqual(a, b);
        assert(a >= 1 && a <= size);
        assert(b === null || (b >= 1 && b <= size));
        for (const author of [a, b].filter(Boolean)) {
          assert(!scheduled.has(`${turn}/${author}`));
          scheduled.add(`${turn}/${author}`);
          appearances.set(author, (appearances.get(author) ?? 0) + 1);
        }
        const voters = size - (b === null ? 1 : 2);
        if (size <= 2) assert.equal(voters, 0);
        questions.push(b === null);
      }
      assert.equal(appearances.size, size);
      assert([...appearances.values()].every(count => count === 3));
      const batchSizes = new Map();
      duels.forEach((_, i) => {
        const batch = Math.floor(i / 3);
        batchSizes.set(batch, (batchSizes.get(batch) ?? 0) + 1);
      });
      assert([...batchSizes.values()].every(length => length <= 3));
    }
    if (size > 1 && size % 2) assert.equal(new Set(houseOpponents).size, 3);
    const reserved = questions.filter(Boolean).length;
    assert(questions.length <= questionCount);
    assert(reserved <= houseCount);
    // Reservar primero las preguntas de La casa no crea solapamiento.
    let house = 0;
    let human = reserved;
    assert.equal(new Set(questions.map(isHouse => isHouse ? house++ : human++)).size, questions.length);
  });
}

function score({ present, votes, human, round }) {
  const [a, b] = votes;
  const winner = present[0] !== present[1] ? Number(present[1])
    : present[0] && a !== b ? Number(b > a) : null;
  const tie = present.every(Boolean) && a === b && a + b > 0;
  return human.map((isHuman, side) => (isHuman ? side === winner ? 1000 : tie ? 500 : 0 : 0)
    * (round === 3 ? 2 : 1));
}

test('ausencias, cero votos, empate positivo y multiplicador sin puntos para La casa', () => {
  const base = { present: [true, true], votes: [0, 0], human: [true, true], round: 1 };
  assert.deepEqual(score(base), [0, 0]);
  assert.deepEqual(score({ ...base, present: [true, false] }), [1000, 0]);
  assert.deepEqual(score({ ...base, present: [false, false] }), [0, 0]);
  assert.deepEqual(score({ ...base, votes: [1, 1], round: 3 }), [1000, 1000]);
  assert.deepEqual(score({ ...base, votes: [1, 0], round: 3 }), [2000, 0]);
  assert.deepEqual(score({ ...base, present: [false, true], human: [true, false], round: 3 }), [0, 0]);
  const points = [2000, 2000, 1000, 0];
  assert.deepEqual(points.map(score => 1 + points.filter(other => other > score).length), [1, 1, 3, 4]);
  assert.match(motor, /rank\(\) over\(order by points desc\)/);
});

test('modelo de pausa, reconexión y dos avances con la misma versión', () => {
  let state = { version: 1, deadline: 45000, remaining: null, scored: 0 };
  const submit = (command, version, now) => {
    if (state.version !== version) return false;
    if (command === 'pause' && state.deadline > now) {
      state = { ...state, version: version + 1, remaining: state.deadline - now, deadline: null };
    } else if (command === 'resume' && state.remaining !== null) {
      state = { ...state, version: version + 1, deadline: now + state.remaining, remaining: null };
    } else if (command === 'advance' && state.deadline !== null && now >= state.deadline) {
      state = { ...state, version: version + 1, deadline: null, scored: state.scored + 1 };
    } else return false;
    return true;
  };
  assert(submit('pause', 1, 15000));
  state = JSON.parse(JSON.stringify(state));
  assert.equal(state.remaining, 30000);
  assert(!submit('advance', 2, 50000));
  assert(submit('resume', 2, 90000));
  assert.equal(state.deadline, 120000);
  assert(!submit('advance', 3, 119999));
  assert(submit('advance', 3, 120000));
  assert(!submit('advance', 3, 120001));
  assert.equal(state.scored, 1);
  assert.match(motor, /p_version<v_game.phase_version/);
  assert.match(motor, /v_game.phase_deadline := v_now\+v_run.pause_remaining/);
});

test('3E: simulación completa con reloj virtual, vistas privadas y RPC versionadas', async () => {
  const {
    latestGameView, matchCommand, matchHostControl, matchRemaining, matchSubmit,
  } = await import('../src/features/match/matchSession.js');
  const ok = data => ({ status: 200, data: { ok: true, data } });
  const denied = code => ({ status: 200, data: { ok: false, error: { code } } });

  for (const size of [1, 2, 3, 8, 17, 25]) {
    const players = Array.from({ length: size }, (_, i) => i + 1);
    const totals = new Map(players.map(id => [id, 0]));
    let now = 0;
    let version = 1;
    let round = 1;
    let phase = 'starting';
    let remainingPaused = null;
    let deadline = null;
    let drafts = new Map();
    let ballots = new Map();
    let batch = [];

    function snapshot(payload = {}) {
      return {
        clockAnchor: now,
        game: { id: 'game', phase_version: version, round_number: round,
          phase_deadline: deadline === null ? null : new Date(deadline).toISOString() },
        match: { phase, server_time: new Date(now).toISOString(), paused: remainingPaused !== null,
          remaining_ms: remainingPaused, ...payload },
      };
    }

    function actor(player) {
      return { rpc(name, parameters) {
        return { abortSignal() {
          if (name === 'match_command') {
            assert.equal(parameters.p_game_id, 'game');
            if (player) return denied('NOT_AUTHORIZED');
            if (version !== parameters.p_version) return ok({ applied: false, version });
            const action = parameters.p_action;
            if (action === 'advance' && remainingPaused !== null) return denied('MATCH_PAUSED');
            if (action === 'advance' && deadline !== null && now < deadline) return denied('DEADLINE_NOT_REACHED');
            if (action === 'pause') { remainingPaused = deadline - now; deadline = null; }
            if (action === 'resume') { deadline = now + remainingPaused; remainingPaused = null; }
            return ok({ applied: true, version: ++version });
          }
          assert.equal(name, 'match_submit');
          const { p_duel_id: id, p_kind: kind, p_value: value } = parameters;
          const duel = batch.find(item => item.id === id);
          const author = duel && [duel.a, duel.b].includes(player);
          if (!duel || (kind === 'answer' && !author)) return denied('NOT_AUTHORIZED');
          if (kind === 'vote' && author) return denied('NOT_ELIGIBLE_TO_VOTE');
          const entries = kind === 'answer' ? drafts : ballots;
          const key = id + '/' + player;
          if (entries.has(key)) return entries.get(key) === value ? ok({ replayed: true })
            : denied(kind === 'answer' ? 'ANSWER_ALREADY_SUBMITTED' : 'VOTE_ALREADY_CAST');
          if (remainingPaused !== null) return denied('MATCH_PAUSED');
          if (now >= deadline) return denied(kind === 'answer' ? 'ANSWER_DEADLINE_PASSED' : 'VOTE_DEADLINE_PASSED');
          entries.set(key, value);
          return ok({ accepted: true });
        } };
      } };
    }

    const tv = actor(null);
    const beforeStart = snapshot();
    await assert.rejects(matchCommand(actor(1), beforeStart.game, 'start'), { code: 'NOT_AUTHORIZED' });
    assert((await matchCommand(tv, beforeStart.game, 'start')).applied);
    for (round = 1; round <= 3; round += 1) {
      const appearances = new Map(players.map(id => [id, 0]));
      const duels = plan(size, round).map((duel, index) => ({ ...duel, id: `${round}/${index}` }));
      drafts = new Map();
      ballots = new Map();
      for (const turn of [...new Set(duels.map(duel => duel.turn))]) {
        phase = 'answering';
        deadline = now + 45000;
        batch = duels.filter(duel => duel.turn === turn);
        assert.equal(matchRemaining(snapshot(), now), 45000);
        assert.equal(matchHostControl(snapshot(), 45000), 'pause');
        if (round === 1 && turn === 1) {
          const active = snapshot();
          now += 10000;
          await matchCommand(tv, active.game, 'pause');
          const paused = JSON.parse(JSON.stringify(snapshot()));
          now += 90000;
          assert.equal(matchRemaining(paused, now), 35000);
          assert.equal(matchHostControl(paused, 35000), 'resume');
          await assert.rejects(matchCommand(tv, paused.game, 'advance'), { code: 'MATCH_PAUSED' });
          await matchCommand(tv, paused.game, 'resume');
          assert.equal(latestGameView(snapshot(), paused).game.phase_version, version);
        }
        for (const player of players) {
          const question = batch.find(duel => [duel.a, duel.b].includes(player));
          if (!question) continue;
          appearances.set(player, appearances.get(player) + 1);
          // Deja una ausencia humana para probar la incomparecencia después.
          if (turn === 1 && player === question.a && question.b !== null && batch[0] === question) continue;
          const phone = actor(player);
          await matchSubmit(phone, question.id, 'answer', 'Mi respuesta');
          const recovered = JSON.parse(JSON.stringify(snapshot({ my_question: {
            duel_id: question.id, submitted: drafts.has(question.id + '/' + player),
          } })));
          assert.equal(recovered.match.my_question.submitted, true);
          assert((await matchSubmit(actor(player), question.id, 'answer', 'Mi respuesta')).replayed);
          await assert.rejects(matchSubmit(phone, question.id, 'answer', 'Otra'), { code: 'ANSWER_ALREADY_SUBMITTED' });
        }
        const current = snapshot();
        await assert.rejects(matchCommand(tv, current.game, 'advance'), { code: 'DEADLINE_NOT_REACHED' });
        now = deadline;
        assert.equal(matchHostControl(current, matchRemaining(current, now)), 'advance');
        const duplicate = await Promise.all([matchCommand(tv, current.game, 'advance'), matchCommand(tv, current.game, 'advance')]);
        assert.equal(duplicate.filter(result => result.applied).length, 1);
      }
      assert.deepEqual([...appearances.values()], players.map(() => 3));

      for (let i = 0; i < duels.length; i += 3) {
        batch = duels.slice(i, i + 3);
        const live = batch.filter(duel => players.some(id => ![duel.a, duel.b].includes(id)) &&
          drafts.has(duel.id + '/' + duel.a) && (duel.b === null || drafts.has(duel.id + '/' + duel.b)));
        if (live.length) {
          assert(size >= 3);
          phase = 'voting';
          deadline = now + 45000;
          for (const duel of live) {
            await assert.rejects(matchSubmit(actor(duel.a), duel.id, 'vote', 'A'), { code: 'NOT_ELIGIBLE_TO_VOTE' });
            const [a, b, late] = players.filter(id => ![duel.a, duel.b].includes(id));
            await matchSubmit(actor(a), duel.id, 'vote', 'A');
            await assert.rejects(matchSubmit(actor(a), duel.id, 'vote', 'B'), { code: 'VOTE_ALREADY_CAST' });
            if (b) await matchSubmit(actor(b), duel.id, 'vote', 'B');
            const recovered = JSON.parse(JSON.stringify(snapshot({ my_vote: ballots.get(duel.id + '/' + a) })));
            assert.equal(recovered.match.my_vote, 'A');
            if (late) {
              const saved = now;
              now = deadline;
              await assert.rejects(matchSubmit(actor(late), duel.id, 'vote', 'A'), { code: 'VOTE_DEADLINE_PASSED' });
              now = saved;
            }
          }
          now = deadline;
          assert((await matchCommand(tv, snapshot().game, 'advance')).applied);
        }
        phase = 'reveal';
        deadline = null;
        for (const duel of batch) {
          const votes = players.map(id => ballots.get(duel.id + '/' + id));
          const points = score({
            votes: ['A', 'B'].map(option => votes.filter(vote => vote === option).length),
            present: [drafts.has(duel.id + '/' + duel.a), duel.b === null || drafts.has(duel.id + '/' + duel.b)],
            human: [true, duel.b !== null], round,
          });
          totals.set(duel.a, totals.get(duel.a) + points[0]);
          if (duel.b !== null) totals.set(duel.b, totals.get(duel.b) + points[1]);
          else assert.equal(points[1], 0);
        }
        assert.equal(matchHostControl(snapshot(), null), 'advance');
        await matchCommand(tv, snapshot().game, 'advance');
      }
      phase = 'round_result';
      const ranking = players.map(id => {
        const points = totals.get(id);
        return { id, points, rank: 1 + [...totals.values()].filter(total => total > points).length };
      }).sort((a, b) => a.rank - b.rank);
      assert.equal(ranking.length, size);
      assert.equal(ranking[0].rank, 1);
      if (size === 1) assert.equal(ranking[0].points, 0);
      assert.equal(matchHostControl(snapshot({ ranking }), null), 'advance');
      assert((await matchCommand(tv, snapshot().game, 'advance')).applied);
      if (round === 3) {
        phase = 'finished';
        const final = snapshot({ ranking });
        assert.equal(matchHostControl(final, null), null);
        assert.deepEqual(JSON.parse(JSON.stringify(final)).match.ranking, ranking);
      }
    }
  }
});
