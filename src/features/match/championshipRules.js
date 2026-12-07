/**
 * Pure read-model helpers for the championship scoreboard.
 *
 * The database must keep the actual ledger and enforce uniqueness per game;
 * clients must never author points or decide which games belong to a championship.
 */
export function championshipTotals(matches) {
  if (!Array.isArray(matches)) return [];
  const seenGames = new Set();
  const totals = new Map();
  for (const match of matches) {
    if (!match || typeof match.game_id !== 'string' || seenGames.has(match.game_id)) continue;
    seenGames.add(match.game_id);
    for (const score of match.scores ?? []) {
      if (!score || typeof score.player_id !== 'string' ||
          !Number.isSafeInteger(score.points) || score.points < 0) continue;
      totals.set(score.player_id, (totals.get(score.player_id) ?? 0) + score.points);
    }
  }
  return [...totals.entries()]
    .map(([player_id,points]) => ({ player_id, points }))
    .sort((a,b) => b.points-a.points || a.player_id.localeCompare(b.player_id))
    .map((row,idx,rows) => ({...row, rank: rows.findIndex(other => other.points === row.points) + 1}));
}

export function gamePointsAlreadyCounted(matches, gameId) {
  return Array.isArray(matches) && matches.some(match => match?.game_id === gameId);
}
