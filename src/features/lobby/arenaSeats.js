// Stable seats in three curved, camera-friendly tiers.
// Every participant is visible at once; no client pagination can hide a player.
const TIER_CAPACITY = [8, 9, 8];

export function arenaSeats(players) {
  if (!Array.isArray(players)) return [];
  const sorted = [...players].sort((a,b) =>
    (Number(a.seat_number ?? Number.MAX_SAFE_INTEGER) - Number(b.seat_number ?? Number.MAX_SAFE_INTEGER)) ||
    String(a.id ?? a.player_id).localeCompare(String(b.id ?? b.player_id)));
  return sorted.slice(0,25).map((player,index) => {
    const tier = index < 8 ? 0 : index < 17 ? 1 : 2;
    const slot = index - (tier === 0 ? 0 : tier === 1 ? 8 : 17);
    const capacity = TIER_CAPACITY[tier];
    // Back and front tiers have slightly less depth than the center tier.
    const normalized = capacity < 2 ? 0 : (slot / (capacity - 1)) * 2 - 1;
    return {
      player,
      tier,
      slot,
      arcOffset: Math.round(Math.pow(Math.abs(normalized),2) * (tier === 1 ? 16 : 12)),
      angle: Math.round(normalized * (tier === 1 ? 14 : 11)),
    };
  });
}
