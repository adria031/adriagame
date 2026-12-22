// Resumen de la partida en la tele: la tele apunta los mejores momentos de cada revelación que ve
// y al acabar un juego suelto monta unas diapositivas antes del podio. Solo usa lo que ya está en pantalla.

const STORE = 'adriagame:recap:';
const read = key => { try { return JSON.parse(sessionStorage.getItem(STORE + key)) ?? null; } catch { return null; } };
const write = (key, value) => { try { sessionStorage.setItem(STORE + key, JSON.stringify(value)); } catch { /* sin almacenamiento */ } };

function update(game, key, change) {
  if (!game || !key) return;
  const data = read(game) ?? { seen: [] };
  if (data.seen.includes(key)) return;
  data.seen = [...data.seen, key].slice(-200);
  change(data);
  write(game, data);
}

const textOf = option => option?.lines?.length ? option.lines.join(' / ') : option?.text ?? '';

export function collectRespondelo(gameId, match) {
  if (match?.phase !== 'reveal' || !match.duels?.length) return;
  for (const duel of match.duels) {
    const total = duel.options.reduce((sum, option) => sum + (option.votes ?? 0), 0);
    if (!total) continue;
    update('match/' + gameId, 'duel/' + duel.duel_id, data => {
      data.answers = [...(data.answers ?? []), ...duel.options.filter(option => !option.is_house).map(option => ({
        question: duel.question, text: textOf(option), author: option.author_id ?? null, name: option.author_name,
        votes: option.votes ?? 0, total }))].slice(-60);
    });
  }
}

export function collectLie(view) {
  if (view?.phase !== 'reveal' || !view.options?.length) return;
  update('lie/' + view.id, 'q/' + view.number, data => {
    const lies = view.options.filter(option => !option.truth && !option.house && option.voters?.length);
    data.lies = [...(data.lies ?? []), ...lies.map(option => ({ prompt: view.prompt, text: option.text,
      authors: option.authors ?? [], fooled: option.voters.length }))].slice(-60);
    const truth = view.options.find(option => option.truth);
    data.truths = { ...(data.truths ?? {}) };
    for (const id of truth?.voters ?? []) data.truths[id] = (data.truths[id] ?? 0) + 1;
  });
}

export function collectSketch(view) {
  if (view?.phase !== 'reveal' || !view.drawings?.length) return;
  const total = view.drawings.reduce((sum, drawing) => sum + (drawing.voters?.length ?? 0), 0);
  if (!total) return;
  update('sketch/' + view.id, 'r/' + (view.deadline ?? view.version), data => {
    data.drawings = [...(data.drawings ?? []), ...view.drawings.filter(drawing => drawing.strokes?.length).map(drawing => ({
      word: view.word, strokes: drawing.strokes, author: drawing.player_id, votes: drawing.voters?.length ?? 0, total }))].slice(-12);
  });
}

export function collectQuiz(view) {
  if (view?.phase !== 'reveal') return;
  update('quiz/' + view.id, 'p/' + view.position, data => {
    data.correct = { ...(data.correct ?? {}) };
    data.streak = { ...(data.streak ?? {}) };
    for (const player of view.players) {
      if (player.correct) data.correct[player.id] = (data.correct[player.id] ?? 0) + 1;
      data.streak[player.id] = Math.max(data.streak[player.id] ?? 0, player.streak ?? 0);
    }
    data.questions = (data.questions ?? 0) + 1;
  });
}

const best = (list, score) => list.reduce((top, item) => !top || score(item) > score(top) ? item : top, null);
// Suma de votos por autor.
const totals = (list, key) => list.reduce((sum, item) => { const id = key(item); if (id) sum[id] = (sum[id] ?? 0) + item.votes; return sum; }, {});
const leader = map => Object.entries(map ?? {}).sort((a, b) => b[1] - a[1])[0] ?? null;

// Diapositivas del resumen (sin las de apertura y cierre). Menos de dos: no hay resumen.
export function recapSlides(game, players = []) {
  const data = read(game);
  if (!data) return [];
  const who = (id, name) => players.find(player => player.player_id === id) ?? (name ? players.find(player => player.display_name === name) : null)
    ?? (name ? { display_name: name } : null);
  const slides = [];
  if (data.answers?.length) {
    const top = best(data.answers, item => item.votes + item.votes / item.total);
    if (top?.votes) slides.push({ kind: 'answer', title: 'La respuesta de la partida', question: top.question, text: top.text,
      player: who(top.author, top.name), detail: `${top.votes} de ${top.total} votos` });
    const star = leader(totals(data.answers, item => item.author ?? item.name));
    if (star && star[1] >= 3) slides.push({ kind: 'person', title: 'El más votado', player: who(star[0], star[0]),
      detail: `${star[1]} votos en total` });
    const flop = data.answers.find(item => item.votes === 0 && item.total >= 2 && item.text);
    if (flop) slides.push({ kind: 'answer', title: 'El patinazo', question: flop.question, text: flop.text, flop: true,
      player: who(flop.author, flop.name), detail: 'Ni un solo voto' });
  }
  if (data.lies?.length) {
    const top = best(data.lies, item => item.fooled);
    slides.push({ kind: 'lie', title: 'La mentira que más coló', question: top.prompt, text: top.text,
      player: who(top.authors[0]), detail: `${top.fooled} ${top.fooled === 1 ? 'persona cayó' : 'personas cayeron'}` });
    const detective = leader(data.truths);
    if (detective && detective[1] >= 2) slides.push({ kind: 'person', title: 'El detective', player: who(detective[0]),
      detail: `Encontró la verdad ${detective[1]} veces` });
  }
  if (data.drawings?.length) {
    const top = best(data.drawings, item => item.votes + item.votes / item.total);
    if (top?.votes) slides.push({ kind: 'drawing', title: 'El dibujo estrella', question: top.word, strokes: top.strokes,
      player: who(top.author), detail: `${top.votes} de ${top.total} votos` });
    const artist = leader(totals(data.drawings, item => item.author));
    if (artist && artist[1] >= 2) slides.push({ kind: 'person', title: 'El artista de la partida', player: who(artist[0]),
      detail: `${artist[1]} votos para sus dibujos` });
  }
  if (data.questions) {
    const brain = leader(data.correct);
    if (brain) slides.push({ kind: 'person', title: 'El cerebrito', player: who(brain[0]),
      detail: `${brain[1]} de ${data.questions} preguntas acertadas` });
    const streak = leader(data.streak);
    if (streak && streak[1] >= 3) slides.push({ kind: 'person', title: 'La racha más larga', player: who(streak[0]),
      detail: `${streak[1]} aciertos seguidos` });
  }
  return slides.filter(slide => slide.player || slide.kind !== 'person');
}

// Créditos finales: lo mejor de todos los juegos de esta noche que ha visto esta tele.
export function nightHighlights() {
  const games = [];
  try {
    for (let index = 0; index < sessionStorage.length; index += 1) {
      const key = sessionStorage.key(index);
      if (key?.startsWith(STORE) && !key.endsWith(':shown')) games.push(read(key.slice(STORE.length)));
    }
  } catch { /* sin almacenamiento: créditos sin frases */ }
  const answers = games.flatMap(game => game?.answers ?? []).filter(item => item.votes > 0 && item.text);
  const lies = games.flatMap(game => game?.lies ?? []).filter(item => item.fooled > 0);
  const correct = {};
  for (const game of games) for (const [id, value] of Object.entries(game?.correct ?? {})) correct[id] = (correct[id] ?? 0) + value;
  const uniqueBest = list => list.filter((item, index) => list.findIndex(other => other.text === item.text) === index);
  return {
    answers: uniqueBest([...answers].sort((a, b) => b.votes - a.votes || b.votes / b.total - a.votes / a.total)).slice(0, 3),
    lie: [...lies].sort((a, b) => b.fooled - a.fooled)[0] ?? null,
    brain: Object.entries(correct).sort((a, b) => b[1] - a[1])[0] ?? null,
  };
}
