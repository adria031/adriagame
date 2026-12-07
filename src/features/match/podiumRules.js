/**
 * Pure, presentation-only checks for podium ties.
 *
 * The database remains authoritative for eligibility, voting and podium order.
 * This module does not resolve ties or award points.
 */
export function podiumTieGroups(ranking, podiumSize = 3) {
  if (!Array.isArray(ranking) || !Number.isInteger(podiumSize) || podiumSize < 1) {
    return [];
  }
  const byRank = new Map();
  for (const row of ranking) {
    if (!row || typeof row.player_id !== 'string' || !Number.isInteger(row.rank) ||
        row.rank < 1 || row.rank > podiumSize) continue;
    const atRank = byRank.get(row.rank) ?? [];
    if (!atRank.includes(row.player_id)) atRank.push(row.player_id);
    byRank.set(row.rank, atRank);
  }
  return [...byRank.entries()]
    .filter(([, playerIds]) => playerIds.length > 1)
    .sort(([a], [b]) => a - b)
    .map(([rank, playerIds]) => ({ rank, playerIds: [...playerIds].sort() }));
}

/** A tied group is resolved only when all its positions are determined. */
export function hasPendingPodiumTies(ranking, podiumSize = 3) {
  return podiumTieGroups(ranking, podiumSize).length > 0;
}

/**
 * Tie-breaker voters are other active participants, never the tied authors.
 * The server must independently enforce this condition.
 */
export function podiumTieElectorIds(participants, tiedPlayerIds) {
  if (!Array.isArray(participants) || !Array.isArray(tiedPlayerIds)) return [];
  const tied = new Set(tiedPlayerIds);
  return [...new Set(participants
    .filter(player => player && player.status === 'active' && typeof player.player_id === 'string' && !tied.has(player.player_id))
    .map(player => player.player_id))].sort();
}
