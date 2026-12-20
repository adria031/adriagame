import { LobbyError, roomRpc } from '../../lib/supabase/lobby.js';

export async function getGameView(client, code, fullMatch = false) {
  const requestStarted = performance.now();
  const view = await roomRpc(client, fullMatch ? 'get_match_view' : 'get_game_view', { p_code: code });
  if (!fullMatch && view.game.status === 'match_playing') return getGameView(client, code, true);
  // Project the server clock onto the browser's monotonic clock.
  const clockAnchor = (requestStarted + performance.now()) / 2;
  if (view.match) {
    const [championship, postgame] = await Promise.all([
      // El campeonato solo se enseña con la clasificación en pantalla: no hace falta pedirlo en cada consulta.
      view.match.ranking ? roomRpc(client, 'championship_view', { p_game_id: view.game.id }) : Promise.resolve(null),
      view.match.phase === 'finished'
        ? roomRpc(client, 'postgame_ballot_view', { p_game_id: view.game.id })
        : Promise.resolve(null),
    ]);
    return { ...view, championship, ...(postgame ? { postgame } : {}), clockAnchor };
  }
  return { ...view, clockAnchor };
}

import { readSketch } from '../sketch/useSketch.js';
import { readLie } from '../mentiroso/useLie.js';
import { readQuiz } from '../adivinalo/quizSession.js';
import { readFiesta } from '../fiesta/useFiesta.js';

export async function readHostRoom(client, room, fullMatch) {
  const lobby = await roomRpc(client, 'list_room_players', { p_room_id: room.id });
  if (lobby.room_status !== 'playing') return { lobby };
  // Entre minijuegos de La Gran Fiesta no hay partida de ningún modo: la pantalla es de Fiesta.
  const fiesta = await readFiesta(client, room.id);
  if (fiesta && fiesta.phase !== 'playing') return { lobby, quizActive: true };
  if (await readLie(client, room.id) || await readSketch(client, room.id) || await readQuiz(client, room.id)) return { lobby, quizActive: true };

  const gameView = await getGameView(client, room.code, fullMatch);
  return { lobby, gameView };
}

export async function readPlayerGame(client, code, fullMatch) {
  const view = await getGameView(client, code, fullMatch);
  if (view.role !== 'player' || !view.me) throw new LobbyError('rpc', 'NOT_AUTHORIZED');
  return view;
}

async function recoverQuizPlayer(client, code) {
  const {data: recovered, error: recoveryError} = await client.rpc('quiz_recover', {p_code: code});
  if (recoveryError) throw recoveryError;
  return recovered;
}

export async function readPlayerRoom(client, code) {
  // Entre minijuegos de La Gran Fiesta, el móvil se recupera con su Fiesta.
  const {data: fiesta, error: fiestaError} = await client.rpc('fiesta_recover', {p_code: code});
  if (fiestaError) throw fiestaError;
  if (fiesta) return fiesta;
  const recovered = await recoverQuizPlayer(client, code);
  if (recovered) return recovered;
  let room;
  try {
    ({ room } = await roomRpc(client, 'get_joinable_room', { p_code: code }));
  } catch (failure) {
    if (failure.code !== 'ROOM_CLOSED') throw failure;
    // The host can start the quiz between the recovery and lobby reads.
    const startedQuiz = await recoverQuizPlayer(client, code);
    if (startedQuiz) return startedQuiz;
    try {
      const gameView = await readPlayerGame(client, code);
      return { room: gameView.room, gameView };
    } catch (gameFailure) {
      if (!['NOT_AUTHORIZED', 'ROOM_CLOSED'].includes(gameFailure.code)) throw gameFailure;
      // The podium may have returned to the selector between the lobby and match reads.
      const returnedQuiz = await recoverQuizPlayer(client, code);
      if (returnedQuiz) return returnedQuiz;
      try {
        ({ room } = await roomRpc(client, 'get_joinable_room', { p_code: code }));
      } catch (closed) {
        if (closed.code !== 'ROOM_CLOSED') throw closed;
        const {data: lie, error: lieError} = await client.rpc('lie_recover', {p_code: code});
        if (lieError) throw lieError;
        if (lie) return lie;
        const {data, error} = await client.rpc('sketch_recover', {p_code: code});
        if (error) throw error;
        if (data) return data;
        throw closed;
      }
    }
  }

  const { player } = await roomRpc(client, 'get_my_player', { p_room_id: room.id });
  if (['expired', 'removed'].includes(player?.status)) {
    // The host may have started between the two lobby reads.
    try {
      const gameView = await readPlayerGame(client, code);
      return { room: gameView.room, gameView };
    } catch (failure) {
      if (failure.code !== 'NOT_AUTHORIZED') throw failure;
    }
  }
  return { room, player };
}
