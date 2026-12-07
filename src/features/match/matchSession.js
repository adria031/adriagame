import { roomRpc } from '../../lib/supabase/lobby.js';

export function matchCommand(client, game, action) {
  return roomRpc(client, 'match_command', {
    p_game_id: game.id, p_action: action, p_version: game.phase_version,
  });
}

export function matchSubmit(client, duelId, kind, value) {
  return roomRpc(client, 'match_submit', { p_duel_id: duelId, p_kind: kind, p_value: value });
}

export function latestGameView(previous, next) {
  if (previous?.game.id !== next.game.id) return next;
  const difference = next.game.phase_version - previous.game.phase_version;
  if (difference < 0 || (difference === 0 && next.clockAnchor < previous.clockAnchor)) return previous;
  return next;
}

export function matchRemaining(view, now) {
  const { match, game, clockAnchor } = view;
  if (match.paused) return Math.max(0, match.remaining_ms);
  if (!game.phase_deadline) return null;
  const remaining = Date.parse(game.phase_deadline) - Date.parse(match.server_time) - Math.max(0, now - clockAnchor);
  return Number.isFinite(remaining) ? Math.max(0, remaining) : null;
}

export function matchHostControl(view, remaining) {
  if (view.match.paused) return 'resume';
  if (view.match.phase === 'finished') return null;
  if ((view.match.phase === 'voting' && view.match.all_voted) ||
      (view.match.phase === 'answering' && view.match.all_answered)) return 'advance';
  if (remaining === null) {
    return ['intro', 'round_intro', 'question', 'reveal', 'round_result'].includes(view.match.phase) ? 'advance' : null;
  }
  return remaining === 0 ? 'advance' : 'pause';
}
