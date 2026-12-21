import { PODIUM_CUES } from '../fiesta/presenter.js';
// Momentos del show en el móvil: qué le ha pasado a este jugador en cada revelación y quién gana al final.
// Todo sale de lo que el servidor ya manda a este móvil; aquí solo se decide qué enseñar (no se puntúa nada).

const STORE = 'adriagame:show:';
const number = new Intl.NumberFormat('es-ES');
const plural = (value, one, many) => `${number.format(value)} ${value === 1 ? one : many}`;

function read(key, fallback) {
  try { return JSON.parse(sessionStorage.getItem(STORE + key)) ?? fallback; } catch { return fallback; }
}
function write(key, value) {
  try { sessionStorage.setItem(STORE + key, JSON.stringify(value)); } catch { /* sin almacenamiento: no pasa nada */ }
}

// Respóndelo no dice al móvil qué respuesta es suya al revelar: se apuntan los duelos que este móvil contestó.
export function rememberMyDuel(gameId, duelId) {
  if (!gameId || !duelId) return;
  const list = read('duels:' + gameId, []);
  if (!list.includes(duelId)) write('duels:' + gameId, [...list, duelId].slice(-40));
}
function myDuels(gameId) { return new Set(read('duels:' + gameId, [])); }

const optionText = option => option?.lines?.length ? option.lines.join(' / ') : option?.text ?? '';

// La revelación que está viendo este jugador ahora mismo, o null.
export function revealMoment({ fiesta, fiestaElapsed = 0, lying, drawing, quiz, quizMe, match, matchGameId, myName }) {
  if (fiesta) {
    // Podio de La Gran Fiesta: redoble en todos los móviles justo antes de que la tele descubra al campeón.
    if (fiesta.phase === 'podium' && fiestaElapsed > PODIUM_CUES.second * 1000 && fiestaElapsed < PODIUM_CUES.first * 1000)
      return { key: 'fiesta/' + fiesta.id + '/podium', tone: 'neutral', hold: true, title: '¿Quién gana?', stat: null };
    if (fiesta.phase !== 'final_reveal' || !fiesta.final) return null;
    const mine = fiesta.final.candidates.filter(item => item.author_id === fiesta.me && item.stars > 0);
    const stars = mine.length ? Math.max(...mine.map(item => item.stars)) : 0;
    return { key: 'fiesta/' + fiesta.id + '/final/' + fiesta.final.index, tone: stars ? 'win' : 'neutral',
      title: stars ? '¡Tu candidato gana!' : '¡Se descubren los autores!', detail: stars ? `+${plural(stars, 'estrella', 'estrellas')}` : null,
      stat: { kind: 'final', stars } };
  }
  if (lying) {
    if (lying.phase !== 'reveal' || !lying.me) return null;
    const awards = lying.awards ?? [];
    const points = awards.reduce((sum, award) => sum + award.points, 0);
    const fooled = awards.find(award => award.reason === 'fooled')?.quantity ?? 0;
    const truth = awards.some(award => award.reason === 'truth');
    const key = 'lie/' + lying.id + '/' + (lying.deadline ?? lying.number);
    if (lying.excluded) return { key, tone: fooled ? 'win' : 'lose',
      title: fooled ? `¡Han caído ${number.format(fooled)}!` : 'Nadie se la ha tragado', detail: `+${plural(points, 'punto', 'puntos')}`,
      stat: { kind: 'lie', fooled } };
    return { key, tone: truth ? 'win' : 'lose', title: truth ? '¡Has pillado la verdad!' : '¡Te la han colado!',
      detail: `+${plural(points, 'punto', 'puntos')}`, stat: { kind: 'lie', truth } };
  }
  if (drawing) {
    if (drawing.phase !== 'reveal' || !drawing.me) return null;
    const key = 'sketch/' + drawing.id + '/' + (drawing.deadline ?? drawing.version);
    if (!drawing.excluded) return { key, tone: 'neutral', title: '¡Veredicto!', detail: 'Mira la tele', stat: null };
    const awards = drawing.awards ?? [];
    const votes = awards.find(award => award.reason === 'votes')?.quantity ?? 0;
    const sweep = awards.some(award => award.reason === 'sweep');
    const points = awards.reduce((sum, award) => sum + award.points, 0);
    return { key, tone: votes ? 'win' : 'lose', title: sweep ? '¡Arrasas!' : votes ? '¡Te han votado!' : 'Ni un voto…',
      detail: `${plural(votes, 'voto', 'votos')} · +${plural(points, 'punto', 'puntos')}`, stat: { kind: 'sketch', votes, sweep } };
  }
  if (quiz) {
    if (quiz.phase !== 'reveal') return null;
    const me = quiz.players.find(player => player.id === quizMe);
    if (!me) return null;
    return { key: 'quiz/' + quiz.id + '/' + quiz.position, tone: me.correct ? 'win' : 'lose',
      title: me.correct ? '¡Acierto!' : '¡Fallo!', detail: `+${plural(me.awarded_points ?? 0, 'punto', 'puntos')}`,
      stat: { kind: 'quiz', correct: Boolean(me.correct), streak: me.streak ?? 0 } };
  }
  if (match?.phase === 'reveal' && match.duels?.length) {
    const key = 'match/' + match.duels.map(duel => duel.duel_id).join('+');
    const answered = myDuels(matchGameId);
    for (const duel of match.duels) {
      const option = answered.has(duel.duel_id) ? duel.options.find(item => !item.is_house && item.author_name === myName) : null;
      if (!option) continue;
      const votes = option.votes ?? 0;
      const won = duel.winner === option.option;
      return { key, tone: won ? 'win' : duel.winner ? 'lose' : 'neutral',
        title: won ? '¡Tu respuesta gana!' : duel.winner ? 'Esta vez no…' : '¡Empate!',
        detail: `${plural(votes, 'voto', 'votos')} · +${plural(option.points ?? 0, 'punto', 'puntos')}`,
        stat: { kind: 'match', votes, won, text: optionText(option) } };
    }
    const voted = match.duels.find(duel => duel.my_vote);
    if (voted) {
      const won = voted.winner === voted.my_vote;
      return { key, tone: won ? 'win' : 'neutral', title: won ? '¡Votaste a la ganadora!' : voted.winner ? 'Tu favorita no ha ganado' : '¡Empate!',
        detail: null, stat: null };
    }
    return { key, tone: 'neutral', title: '¡Veredicto!', detail: 'Mira la tele', stat: null };
  }
  return null;
}

// Fin de juego: quién gana. Dentro de La Gran Fiesta solo cuenta su podio final.
export function winnerMoment({ fiesta, fiestaElapsed = 0, inFiesta, lying, drawing, quiz, quizMe, match, matchView }) {
  const pack = (key, winners, me, players, position, score) =>
    winners.length ? { key, winners, me: winners.some(player => player.player_id === me), position, score,
      total: players.length } : null;
  if (fiesta) {
    if (!['podium', 'awards', 'finished'].includes(fiesta.phase)) return null;
    if (fiesta.phase === 'podium' && fiestaElapsed < PODIUM_CUES.first * 1000) return null;
    const winners = fiesta.players.filter(player => player.rank === 1);
    const me = fiesta.players.find(player => player.player_id === fiesta.me);
    return pack('fiesta/' + fiesta.id + '/' + (fiesta.series_no ?? 1), winners, fiesta.me, fiesta.players, me?.rank,
      me ? plural(me.stars ?? 0, 'estrella', 'estrellas') : null);
  }
  if (inFiesta) return null;
  const fromRanking = (key, ranking, players, me) => {
    const row = ranking.find(entry => entry.player_id === me);
    const winners = ranking.filter(entry => entry.rank === 1)
      .map(entry => ({ ...players.find(player => player.player_id === entry.player_id), ...entry }));
    return pack(key, winners, me, ranking, row?.rank, row ? plural(row.points, 'punto', 'puntos') : null);
  };
  if (lying) return lying.phase === 'finished' && lying.ranking ? fromRanking('lie/' + lying.id, lying.ranking, lying.players, lying.me) : null;
  if (drawing) return drawing.phase === 'finished' && drawing.ranking ? fromRanking('sketch/' + drawing.id, drawing.ranking, drawing.players, drawing.me) : null;
  if (quiz) {
    if (quiz.phase !== 'finished' || !quiz.players.length) return null;
    const ranking = quiz.players.map(player => ({ player_id: player.id, points: player.points ?? 0,
      rank: quiz.players.filter(other => (other.points ?? 0) > (player.points ?? 0)).length + 1 }));
    const players = quiz.players.map(player => ({ ...player, player_id: player.id, display_name: player.name }));
    return fromRanking('quiz/' + quiz.id, ranking, players, quizMe);
  }
  if (match?.phase === 'finished' && match.ranking) {
    const tie = matchView.podium?.required && matchView.podium.phase !== 'resolved';
    return tie ? null : fromRanking('match/' + matchView.game.id, match.ranking, matchView.participants, matchView.me.player_id);
  }
  return null;
}

// Lo que va pasando a este jugador, para su ficha final («scope»: la Fiesta entera o el juego suelto).
export function recordMoment(scope, moment) {
  if (!scope || !moment?.stat) return;
  const stats = read('stats:' + scope, {});
  if (stats.seen?.includes(moment.key)) return;
  const stat = moment.stat;
  stats.seen = [...(stats.seen ?? []), moment.key].slice(-120);
  const bump = (name, by = 1) => { stats[name] = (stats[name] ?? 0) + by; };
  if (stat.kind === 'quiz') { bump('quizTotal'); if (stat.correct) bump('quizCorrect'); stats.streak = Math.max(stats.streak ?? 0, stat.streak); }
  if (stat.kind === 'lie') { if (stat.fooled) bump('fooled', stat.fooled); if (stat.truth) bump('truths'); }
  if (stat.kind === 'sketch') { bump('drawVotes', stat.votes); if (stat.sweep) bump('sweeps'); }
  if (stat.kind === 'match') {
    bump('duelVotes', stat.votes);
    if (stat.won) bump('duelWins');
    if (stat.text && stat.votes > (stats.best?.votes ?? 0)) stats.best = { text: stat.text, votes: stat.votes };
  }
  write('stats:' + scope, stats);
}

export function highlights(scope) {
  const stats = read('stats:' + scope, {});
  const lines = [];
  if (stats.best) lines.push(`Tu mejor respuesta: «${stats.best.text}» (${plural(stats.best.votes, 'voto', 'votos')})`);
  if (stats.duelWins) lines.push(`${plural(stats.duelWins, 'duelo ganado', 'duelos ganados')}`);
  if (stats.quizCorrect) lines.push(`${plural(stats.quizCorrect, 'pregunta acertada', 'preguntas acertadas')}`);
  if (stats.streak >= 3) lines.push(`Mejor racha: ${number.format(stats.streak)} seguidas`);
  if (stats.fooled) lines.push(`${plural(stats.fooled, 'persona cayó', 'personas cayeron')} en tus mentiras`);
  if (stats.truths) lines.push(`${plural(stats.truths, 'verdad encontrada', 'verdades encontradas')}`);
  if (stats.drawVotes) lines.push(`${plural(stats.drawVotes, 'voto', 'votos')} para tus dibujos`);
  return lines;
}

// Una revelación o una celebración ya vista no se repite al recargar la página.
export function seenOnce(key) {
  const list = read('seen', []);
  if (list.includes(key)) return false;
  write('seen', [...list, key].slice(-200));
  return true;
}
