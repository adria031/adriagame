// Estrellas que muestra cada candidato: las de su posición, solo en el mejor candidato de cada autor
// (el servidor reparte por autor la mejor posición).
export function candidateStars(candidates) {
  const voted = candidates.filter(candidate => candidate.votes > 0);
  const rank = candidate => 1 + voted.filter(other => other.votes > candidate.votes).length;
  const best = new Map();
  for (const candidate of voted) {
    const current = best.get(candidate.author_id);
    if (!current || rank(candidate) < rank(current)) best.set(candidate.author_id, candidate);
  }
  return new Map(voted.filter(candidate => best.get(candidate.author_id) === candidate && rank(candidate) <= 3)
    .map(candidate => [candidate.id, [6, 4, 2][rank(candidate) - 1]]));
}

