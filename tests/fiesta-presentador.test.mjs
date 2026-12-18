import assert from 'node:assert/strict';
import test from 'node:test';
import { fiestaScript, standingsComment, voiceSlug } from '../src/features/fiesta/presenter.js';
import { candidateStars } from '../src/features/fiesta/finalRules.js';
import { CHARACTERS_UI } from '../src/ui/adapters/characters.js';

const player = (id, seat, rank, stars, extra = {}) => ({ player_id: id, seat, rank, stars, previous_rank: rank,
  character_id: CHARACTERS_UI[seat].serverId, ...extra });

test('cada personaje tiene su locución de presentación y de nombre', () => {
  assert.equal(voiceSlug('alba'), 'tosti');
  assert.equal(voiceSlug('17_pina'), 'pina');
  assert.equal(CHARACTERS_UI.map(c => voiceSlug(c.serverId)).length, 20);
  assert.equal(voiceSlug('desconocido'), null);
});

test('el guion sigue el orden del documento y nombra a los jugadores por su personaje', () => {
  const players = [player('a', 0, 1, 10), player('b', 1, 2, 8), player('c', 2, 3, 6), player('d', 3, 4, 5)];
  const base = { id: 'x', players, stage_no: 1, series_no: 1 };
  assert.match(fiestaScript({ ...base, phase: 'welcome' })[0].line, /^bienvenida_[12]$/);
  assert.equal(fiestaScript({ ...base, phase: 'welcome', series_no: 2 })[0].line, 'campeonato');
  const parade = fiestaScript({ ...base, phase: 'parade' }).map(e => e.line);
  assert.deepEqual(parade, ['concursantes', 'presenta_tosti', 'presenta_plic', 'presenta_porcio', 'presenta_bu']);
  assert.deepEqual(fiestaScript({ ...base, phase: 'ball' }).map(e => e.line), ['bola_presenta', 'bola_primera']);
  assert.deepEqual(fiestaScript({ ...base, phase: 'ball', stage_no: 3 }).map(e => e.line), ['bola_ultima']);
  assert.deepEqual(fiestaScript({ ...base, phase: 'announce', stage: { mode: 'mentiroso', doubled: true } }).map(e => e.line),
    ['bola_mentiroso', 'doble_recordatorio']);
  const standings = fiestaScript({ ...base, phase: 'standings' }).map(e => e.line);
  assert.deepEqual(standings.slice(-2), ['clasif_farolillo', 'nombre_bu']);
  const podium = fiestaScript({ ...base, phase: 'podium' }).map(e => e.line);
  assert.deepEqual(podium, ['podio_intro', 'podio_tercero', 'nombre_porcio', 'podio_segundo', 'nombre_plic',
    'podio_campeon', 'nombre_tosti', 'podio_felicita']);
  // Las entradas de cada fase empiezan en orden.
  for (const phase of ['parade', 'podium', 'standings']) {
    const at = fiestaScript({ ...base, phase }).map(e => e.at);
    assert.deepEqual(at, [...at].sort((x, y) => x - y));
  }
  // Durante los minijuegos el presentador no habla.
  assert.deepEqual(fiestaScript({ ...base, phase: 'playing' }), []);
});

test('el comentario de la clasificación depende de la situación', () => {
  const tie = [player('a', 0, 1, 10), player('b', 1, 1, 10), player('c', 2, 3, 6), player('d', 3, 4, 5)];
  assert.equal(standingsComment({ stage_no: 1, players: tie }), 'clasif_empate');
  const lead = [player('a', 0, 1, 20), player('b', 1, 2, 12), player('c', 2, 3, 6), player('d', 3, 4, 5)];
  assert.equal(standingsComment({ stage_no: 3, players: lead }), 'clasif_lider');
  assert.equal(standingsComment({ stage_no: 2, players: lead }), 'clasif_mitad');
  const comeback = [player('a', 0, 1, 20, { previous_rank: 4 }), player('b', 1, 2, 19), player('c', 2, 3, 6), player('d', 3, 4, 5)];
  assert.equal(standingsComment({ stage_no: 3, players: comeback }), 'clasif_remontada');
});

test('las estrellas de la final se muestran en el mejor candidato de cada autor', () => {
  const stars = candidateStars([
    { id: '1', author_id: 'a', votes: 3 }, { id: '2', author_id: 'b', votes: 1 }, { id: '3', author_id: 'a', votes: 0 },
  ]);
  assert.deepEqual([...stars], [['1', 3], ['2', 2]]);
  const tie = candidateStars([{ id: '1', author_id: 'a', votes: 2 }, { id: '2', author_id: 'b', votes: 2 }, { id: '3', author_id: 'c', votes: 1 }]);
  assert.deepEqual([...tie], [['1', 3], ['2', 3], ['3', 1]]);
});
