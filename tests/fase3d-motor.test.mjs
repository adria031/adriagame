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
