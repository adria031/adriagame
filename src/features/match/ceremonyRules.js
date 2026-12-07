/**
 * Pure TV presentation helpers. Rankings and points are server-owned.
 * These only decide how to lay out the existing standings.
 */
export function podiumStageRows(ranking) {
  if (!Array.isArray(ranking)) return [];
  const top = ranking.filter(row =>
    row && typeof row.player_id === 'string' &&
    Number.isInteger(row.rank) && row.rank >= 1 && row.rank <= 3);
  const seen = new Set();
  const unique = top.filter(row => {
    if (seen.has(row.player_id)) return false;
    seen.add(row.player_id);
    return true;
  });
  const ordered = unique.sort((a,b) => a.rank-b.rank ||
    a.player_id.localeCompare(b.player_id));
  if (ordered.length === 3 && ordered.every((row,i) => row.rank === i+1)) {
    return [ordered[1],ordered[0],ordered[2]];
  }
  return ordered;
}

export function rankingPages(ranking, pageSize = 6) {
  if (!Array.isArray(ranking) || !Number.isInteger(pageSize) || pageSize < 1) return [];
  const pages = [];
  for (let i=0;i<ranking.length;i+=pageSize) pages.push(ranking.slice(i,i+pageSize));
  return pages;
}


export function roundBumperCopy(round) {
  if (!Number.isInteger(round) || round < 1 || round > 3) return null;
  if (round === 1) return {eyebrow:'RONDA 1 SUPERADA',headline:'El concurso acaba de empezar',next:2};
  if (round === 2) return {eyebrow:'RONDA 2 SUPERADA',headline:'¡Llega la gran final!',next:3};
  return {eyebrow:'TRES RONDAS COMPLETADAS',headline:'¡Vamos a conocer el podio!',next:null};
}
