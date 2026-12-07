import assert from 'node:assert/strict';
import test from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import { createClient } from '@supabase/supabase-js';

const ref = process.env.ADRIA_TEST_SUPABASE_REF;
const key = process.env.ADRIA_TEST_SUPABASE_KEY;

function client() {
  assert(/^[a-z0-9]{20}$/.test(ref) && ref !== 'nmlrnofzevmzfizsyaxp', 'Usa un proyecto Supabase de pruebas');
  assert(key.startsWith('sb_publishable_'), 'Usa una clave publicable del proyecto de pruebas');
  return createClient('https://' + ref + '.supabase.co', key, {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
}

async function newIdentity() {
  const api = client();
  const { data, error } = await api.auth.signInAnonymously();
  assert(!error && data.session, 'No se pudo iniciar Auth de pruebas: ' + (error?.code ?? 'sin sesión'));
  return { api, session: data.session };
}

async function rpc(api, name, args) {
  const { data, error } = await api.rpc(name, args).abortSignal(AbortSignal.timeout(10000));
  assert(!error && typeof data?.ok === 'boolean', name + ': ' + (error?.code ?? 'respuesta inválida'));
  return data;
}

async function ok(api, name, args) {
  const result = await rpc(api, name, args);
  assert(result.ok, name + ': ' + (result.error?.code ?? 'rechazado'));
  return result.data;
}

test('partida 3D real de tres jugadores en Supabase de pruebas', {
  skip: !ref || !key ? 'Requiere referencia y clave publicable de un proyecto de pruebas' : false,
  timeout: 25 * 60 * 1000,
}, async () => {
  const { api: host } = await newIdentity();
  const { room } = await ok(host, 'ensure_host_room');
  let heartbeat;
  try {
    const players = await Promise.all([newIdentity(), newIdentity(), newIdentity()]);
    for (const [i, player] of players.entries()) {
      player.id = (await ok(player.api, 'join_room', {
        p_code: room.code, p_name: 'Prueba 3D ' + i, p_avatar_id: 'nube',
      })).player.id;
    }

    const roomArgs = { p_room_id: room.id };
    const game = (await ok(host, 'start_game', roomArgs)).game;
    const view = (api = host) => ok(api, 'get_match_view', { p_code: room.code });
    const command = (action, version) => ({ p_game_id: game.id, p_action: action, p_version: version });
    const counts = new Map(players.map(({ id }) => [id, 0]));
    const questions = new Map();
    const seenRounds = [];
    let heartbeatFailure;
    heartbeat = setInterval(() => {
      void Promise.all([
        ok(host, 'heartbeat_host', roomArgs),
        ...players.map(({ api }) => ok(api, 'heartbeat_player', roomArgs)),
      ]).catch((error) => { heartbeatFailure = error; });
    }, 30000);

    assert.equal((await rpc(players[0].api, 'match_command', command('start', game.phase_version))).error?.code, 'NOT_AUTHORIZED');
    await ok(host, 'match_command', command('start', game.phase_version));
    let state = await view();
    const initial = await view(players[0].api);
    await ok(host, 'match_command', command('pause', state.game.phase_version));
    state = await view();
    assert.equal(state.match.paused, true);
    assert.equal((await rpc(host, 'match_command', command('advance', state.game.phase_version))).error?.code, 'MATCH_PAUSED');
    const restored = client();
    const { error: restoreError } = await restored.auth.setSession(players[0].session);
    assert(!restoreError, 'No se pudo recuperar la identidad de pruebas');
    players[0].api = restored;
    const afterRestore = await view(restored);
    assert.equal(afterRestore.me.player_id, initial.me.player_id);
    assert.deepEqual(afterRestore.match.my_question, initial.match.my_question);
    await ok(host, 'match_command', command('resume', state.game.phase_version));

    for (let transitions = 0; transitions < 40; transitions++) {
      if (heartbeatFailure) throw heartbeatFailure;
      state = await view();
      const { phase, duels, ranking } = state.match;
      if (phase === 'finished') {
        assert.deepEqual([...counts.values()], [9, 9, 9]);
        assert.equal(questions.size, 15);
        assert.equal(new Set(questions.values()).size, 15);
        assert.deepEqual(seenRounds, [1, 2, 3]);
        assert.equal(ranking.length, 3);
        return;
      }

      if (phase === 'answering') {
        assert.equal(state.match.my_question, undefined);
        for (const player of players) {
          const question = (await view(player.api)).match.my_question;
          if (!question) continue;
          counts.set(player.id, counts.get(player.id) + 1);
          questions.set(question.duel_id, question.question);
          const args = { p_duel_id: question.duel_id, p_kind: 'answer', p_value: 'Respuesta de integración' };
          await ok(player.api, 'match_submit', args);
          assert.equal((await ok(player.api, 'match_submit', args)).replayed, true);
        }
      } else if (phase === 'voting') {
        assert(duels.length > 0 && duels.length <= 3);
        for (const duel of duels) for (const option of duel.options) {
          assert.equal(option.author_name, undefined);
          assert.equal(option.votes, undefined);
        }
        for (const player of players) {
          const privateView = await view(player.api);
          for (const duel of privateView.match.duels.filter(({ can_vote }) => can_vote)) {
            const args = { p_duel_id: duel.duel_id, p_kind: 'vote', p_value: 'A' };
            await ok(player.api, 'match_submit', args);
            assert.equal((await rpc(player.api, 'match_submit', { ...args, p_value: 'B' })).error?.code, 'VOTE_ALREADY_CAST');
          }
        }
      } else if (phase === 'reveal') {
        assert(duels.length <= 3 && duels.every(({ options }) => options.every(option => option.author_name)));
      } else if (phase === 'round_result') {
        seenRounds.push(state.game.round_number);
        assert.equal(ranking.length, 3);
        for (const [i, row] of ranking.entries()) {
          assert.equal(row.rank, 1 + ranking.slice(0, i).filter(({ points }) => points > row.points).length);
        }
      } else assert.fail('Fase inesperada: ' + phase);

      if (state.game.phase_deadline) {
        const remaining = Date.parse(state.game.phase_deadline) - Date.parse(state.match.server_time);
        if (remaining > 250) {
          assert.equal((await rpc(host, 'match_command', command('advance', state.game.phase_version))).error?.code, 'DEADLINE_NOT_REACHED');
          await sleep(remaining + 200);
        }
      }
      const args = command('advance', state.game.phase_version);
      const results = await Promise.all([ok(host, 'match_command', args), ok(host, 'match_command', args)]);
      assert.equal(results.filter(({ applied }) => applied).length, 1);
      assert(results.every(({ version }) => version === state.game.phase_version + 1));
    }
    assert.fail('La partida no terminó dentro de las transiciones previstas');
  } finally {
    clearInterval(heartbeat);
    await ok(host, 'close_room', { p_room_id: room.id });
  }
});
