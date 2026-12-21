import assert from 'node:assert/strict';
import test from 'node:test';

// Simula sessionStorage como en el navegador del móvil.
const store = new Map();
globalThis.sessionStorage = { getItem: k => store.get(k) ?? null, setItem: (k, v) => store.set(k, String(v)) };
const { revealMoment, winnerMoment, recordMoment, highlights, rememberMyDuel, seenOnce } = await import('../src/features/player/showMoments.js');

test('Adivínalo: acierto o fallo propio en la revelación', () => {
  const quiz = { id: 'q', phase: 'reveal', position: 4, players: [{ id: 'a', correct: true, awarded_points: 950, streak: 3 }, { id: 'b', correct: false }] };
  assert.equal(revealMoment({ quiz, quizMe: 'a' }).tone, 'win');
  assert.equal(revealMoment({ quiz, quizMe: 'b' }).title, '¡Fallo!');
  assert.equal(revealMoment({ quiz: { ...quiz, phase: 'answering' }, quizMe: 'a' }), null);
});

test('Respóndelo: el autor sabe si su respuesta gana; quien vota, si acertó con la ganadora', () => {
  rememberMyDuel('g1', 'd1');
  const duel = { duel_id: 'd1', winner: 'B', my_vote: null, options: [
    { option: 'A', author_name: 'Ana', votes: 1, points: 300 }, { option: 'B', author_name: 'Luis', votes: 3, points: 900, text: 'Un pulpo' }] };
  const match = { phase: 'reveal', duels: [duel] };
  const author = revealMoment({ match, matchGameId: 'g1', myName: 'Luis' });
  assert.equal(author.title, '¡Tu respuesta gana!');
  assert.equal(author.stat.text, 'Un pulpo');
  assert.equal(revealMoment({ match, matchGameId: 'g1', myName: 'Ana' }).tone, 'lose');
  const voter = revealMoment({ match: { phase: 'reveal', duels: [{ ...duel, my_vote: 'B' }] }, matchGameId: 'otro', myName: 'Eva' });
  assert.equal(voter.title, '¡Votaste a la ganadora!');
  // Sin haber contestado ese duelo, un nombre repetido no lo convierte en autor.
  assert.notEqual(revealMoment({ match, matchGameId: 'g2', myName: 'Luis' }).title, '¡Tu respuesta gana!');
});

test('Mentiroso y Dibújalo: resultado propio', () => {
  const lying = { id: 'l', phase: 'reveal', me: 'a', excluded: true, deadline: 'x', awards: [{ reason: 'fooled', quantity: 2, points: 1000 }] };
  assert.equal(revealMoment({ lying }).title, '¡Han caído 2!');
  const drawing = { id: 's', phase: 'reveal', me: 'a', excluded: true, deadline: 'y', awards: [] };
  assert.equal(revealMoment({ drawing }).tone, 'lose');
});

test('Ganador: corona para el primero, «ha ganado» para el resto; en la Fiesta solo su podio', () => {
  const players = [{ player_id: 'a', display_name: 'Ana' }, { player_id: 'b', display_name: 'Luis' }];
  const lying = { id: 'l', phase: 'finished', me: 'b', players, ranking: [{ player_id: 'a', rank: 1, points: 10 }, { player_id: 'b', rank: 2, points: 5 }] };
  const moment = winnerMoment({ lying });
  assert.equal(moment.me, false);
  assert.equal(moment.winners[0].display_name, 'Ana');
  assert.equal(moment.position, 2);
  assert.equal(winnerMoment({ lying, inFiesta: true }), null);
  const fiesta = { id: 'f', phase: 'podium', me: 'a', players: [{ player_id: 'a', rank: 1, stars: 9 }, { player_id: 'b', rank: 2, stars: 4 }] };
  assert.equal(winnerMoment({ fiesta, fiestaElapsed: 5000 }), null, 'no se adelanta a la tele');
  assert.equal(winnerMoment({ fiesta, fiestaElapsed: 13000 }).me, true);
  assert.equal(revealMoment({ fiesta, fiestaElapsed: 10000 }).hold, true);
});

test('Ficha: cada revelación cuenta una vez', () => {
  const m = { key: 'quiz/q/1', stat: { kind: 'quiz', correct: true, streak: 3 } };
  recordMoment('quiz/q', m); recordMoment('quiz/q', m);
  recordMoment('quiz/q', { key: 'quiz/q/2', stat: { kind: 'quiz', correct: false, streak: 0 } });
  assert.deepEqual(highlights('quiz/q'), ['1 pregunta acertada', 'Mejor racha: 3 seguidas']);
  assert.equal(seenOnce('k'), true);
  assert.equal(seenOnce('k'), false);
});

test('Resumen de la partida: mejores momentos de Dibújalo y Respóndelo', async () => {
  const { collectSketch, collectRespondelo, recapSlides } = await import('../src/features/recap/recap.js');
  const players = [{ player_id: 'a', display_name: 'Ana' }, { player_id: 'b', display_name: 'Luis' }];
  collectSketch({ id: 's1', phase: 'reveal', deadline: 'd1', word: 'Gato', drawings: [
    { side: 'A', player_id: 'a', strokes: [[1]], voters: ['x', 'y'] }, { side: 'B', player_id: 'b', strokes: [[1]], voters: ['z'] }] });
  const slides = recapSlides('sketch/s1', players);
  assert.deepEqual(slides.map(slide => slide.title), ['El dibujo estrella', 'El artista de la partida']);
  assert.equal(slides[0].player.display_name, 'Ana');
  collectRespondelo('g9', { phase: 'reveal', duels: [{ duel_id: 'd', question: '¿?', options: [
    { option: 'A', author_name: 'Ana', votes: 3, text: 'Sí' }, { option: 'B', author_name: 'Luis', votes: 0, text: 'No' }] }] });
  const answers = recapSlides('match/g9', players).map(slide => slide.title);
  assert.deepEqual(answers, ['La respuesta de la partida', 'El más votado', 'El patinazo']);
});

test('Música de tensión: se activa con un marcador en sus últimos segundos y se apaga al acabar', async () => {
  const { setTensionHandler, setTimerTension } = await import('../src/features/lobby/sfxBus.js');
  const calls = [];
  setTensionHandler(on => calls.push(on));
  setTimerTension('a', true); setTimerTension('b', true); setTimerTension('a', false);
  setTimerTension('b', false); setTimerTension('b', false);
  assert.deepEqual(calls, [false, true, false]);
  setTensionHandler(null);
});
