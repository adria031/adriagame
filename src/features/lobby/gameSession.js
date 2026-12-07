import { LobbyError, roomRpc } from '../../lib/supabase/lobby.js';

export function getGameView(client, code) {
  return roomRpc(client, 'get_game_view', { p_code: code });
}

export async function readHostRoom(client, room, playing) {
  if (!playing) {
    const lobby = await roomRpc(client, 'list_room_players', { p_room_id: room.id });
    if (lobby.room_status !== 'playing') return { lobby };
  }
  return { gameView: await getGameView(client, room.code) };
}

export async function readPlayerGame(client, code) {
  const view = await getGameView(client, code);
  if (view.role !== 'player' || !view.me) throw new LobbyError('rpc', 'NOT_AUTHORIZED');
  return view;
}

export async function readPlayerRoom(client, code) {
  let room;
  try {
    ({ room } = await roomRpc(client, 'get_joinable_room', { p_code: code }));
  } catch (failure) {
    if (failure.code !== 'ROOM_CLOSED') throw failure;
    try {
      const gameView = await readPlayerGame(client, code);
      return { room: gameView.room, gameView };
    } catch (gameFailure) {
      // An outsider must stay on the closed-entry screen. A transient failure
      // remains retryable for a participant recovering their game.
      if (gameFailure.code === 'NOT_AUTHORIZED') throw failure;
      throw gameFailure;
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
