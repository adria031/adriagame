// La Gran Fiesta completa en el navegador (TV + móviles) en el entorno aislado.
// Usage: node fiesta.mjs <outdir> [--players=N] [--shots=all|key]
// Los móviles reales sueltan la bola y votan en la final; los minijuegos se juegan con sus RPC
// (como en las pruebas) para no esperar sus plazos reales, y las pantallas de cada modo se ven igual.
import { chromium } from '/home/claude/adriagame_d/node_modules/playwright/index.mjs';
import pg from 'pg';
import fs from 'node:fs';
import { audit, watch } from '/home/claude/adriagame_d/scripts/entorno-aislado/auditoria-imagenes.mjs';
const OUT = process.argv[2];
const arg = (k, d) => (process.argv.find(a => a.startsWith('--' + k + '=')) || '').split('=')[1] || d;
const N = Number(arg('players', '4'));
const SHOTS = arg('shots', 'all');
const FORCE = arg('force', '').split(',').filter(Boolean); // sorpresa forzada en la primera caída de cada lanzamiento (solo para capturas)
const STOP = Number(arg('stop', '0')); // detiene tras el anuncio de este lanzamiento
fs.mkdirSync(OUT, { recursive: true });
const db = new pg.Pool({ host: '/tmp', port: 54322, user: 'postgres', database: 'adria' });
const q = async (sql, params = []) => (await db.query(sql, params)).rows;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);

async function as(user, fn, args = []) {
  const client = await db.connect();
  try {
    await client.query('begin');
    await client.query("select set_config('request.jwt.claims',$1,true)", [JSON.stringify({ sub: user, role: 'authenticated' })]);
    await client.query('set local role authenticated');
    const sql = 'select public.' + fn + '(' + args.map((_, i) => '$' + (i + 1)).join(',') + ') as value';
    const value = (await client.query(sql, args)).rows[0].value;
    await client.query('commit');
    return value;
  } catch (e) {
    await client.query('rollback');
    return { failed: e.message };
  } finally { client.release(); }
}

const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome', args: ['--autoplay-policy=no-user-gesture-required'] });
const VIDEO = arg('video', '');
const tvContext = await browser.newContext({ viewport: { width: 1920, height: 1080 },
  ...(VIDEO ? { recordVideo: { dir: VIDEO, size: { width: 1920, height: 1080 } } } : {}) });
const tv = await tvContext.newPage();
const videoStart = Date.now();
const timeline = [];
const errors = [];
const problems = [];
const pendingVoices = new Set();
const audited = [];
tv.on('pageerror', e => errors.push('TV ' + e.message));
watch(tv, 'TV', problems, pendingVoices);
await tv.goto('http://localhost:5173/');
await tv.waitForSelector('a[aria-label="Abrir el acceso de jugadores"]', { timeout: 30000 });
const code = (await tv.getAttribute('a[aria-label="Abrir el acceso de jugadores"]', 'href')).split('/').pop();
const names = ['Lucía', 'Marcos', 'Carmen', 'Javi', 'Sofía', 'Pablo', 'Irene', 'Dani', 'Alba', 'Hugo', 'Nerea', 'Óscar', 'Lola', 'Raúl', 'Vega', 'Teo'];
const phones = [];
for (let i = 0; i < N; i++) {
  const page = await (await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 })).newPage();
  page.on('pageerror', e => errors.push(`P${i} ` + e.message));
  watch(page, 'P' + i, problems, pendingVoices);
  await page.goto('http://localhost:5173/play/' + code);
  await page.waitForSelector('#playerName');
  await page.fill('#playerName', names[i]);
  await page.locator('label[data-occupied="false"] input[name="character"]').first().check({ force: true });
  await page.locator('button[type="submit"]').click();
  phones.push(page);
}
await tv.waitForFunction(n => document.querySelectorAll('[class*="lobbyPlayers"] > div').length >= n, N, { timeout: 40000 });
await sleep(2500);
// Cada captura audita antes sus imágenes: rotas, sin cargar o con error HTTP.
const shot = async (p, n) => {
  const result = await audit(p, n, problems);
  audited.push({ screen: n, images: result.images, svgImages: result.svgImages });
  return p.screenshot({ path: `${OUT}/${n}.png` });
};
await shot(tv, `tv_00_sala_${N}j`);
const [room] = await q('select id from public.rooms where code=$1', [code]);
const players = await q('select id,user_id,display_name from public.players where room_id=$1 and status=$2 order by joined_at', [room.id, 'active']);
const host = (await q('select host_user_id from public.rooms where id=$1', [room.id]))[0].host_user_id;
const phoneOf = id => phones[players.findIndex(p => p.id === id)];
tv.on('console', m => { if (m.text().startsWith('[games]')) log('TV', m.text()); });
// Carga: peticiones a la base de datos por función, de la tele y de todos los móviles.
const requests = {}; const startedAt = Date.now();
for (const page of [tv, ...phones]) page.on('request', r => { const m = r.url().match(/\/rpc\/([a-z_]+)/); if (m) requests[m[1]] = (requests[m[1]] || 0) + 1; });
// Vigía: avisa si algún móvil se queda en «sala cerrada» / «no perteneces» (sesión perdida).
const lost = [];
const watcher = setInterval(async () => {
  for (const [i, p] of phones.entries()) {
    const text = await p.evaluate(() => document.body.innerText).catch(() => '');
    if (/sala (está|ya no)|cerrada|No perteneces|Vuelve a entrar/i.test(text) && !lost.some(x => x.i === i && Date.now() - x.t < 20000)) {
      const [f] = await q('select phase, stage_no from game_private.fiesta_matches order by created_at desc limit 1');
      const [r] = await q('select active_mode, status from public.rooms where id=(select room_id from game_private.fiesta_matches order by created_at desc limit 1)');
      lost.push({ i, t: Date.now() }); log('MÓVIL PERDIDO', i, f?.phase, f?.stage_no, r?.active_mode, r?.status, text.slice(0, 120).replace(/\n/g, ' | '));
      await shot(p, `PERDIDO_movil${i}_${Date.now()}`);
    }
  }
}, 2500);

await tv.getByRole('button', { name: /Fiesta/ }).click();
log('Fiesta lanzada');
const seen = new Map();
let stageShots = new Set();
let reloads = 0;
const started = Date.now();
for (let k = 0; k < 2000 && Date.now() - started < 25 * 60 * 1000; k++) {
  const [m] = await q('select * from game_private.fiesta_matches where room_id=$1 and closed_at is null', [room.id]);
  if (!m) { await sleep(500); continue; }
  const key = m.phase + ':' + m.stage_no + ':' + m.final_index + ':' + m.drop_no;
  const first = !seen.has(key);
  if (first) { seen.set(key, Date.now()); log('fase', key); timeline.push({ key, at: (Date.now() - videoStart) / 1000 }); }
  const age = Date.now() - seen.get(key);
  const label = String(seen.size).padStart(2, '0') + '_' + m.phase + (m.stage_no ? '_j' + m.stage_no : '') +
    (m.phase.startsWith('final') ? '_c' + m.final_index : '');
  const expire = () => q("update game_private.fiesta_matches set deadline=clock_timestamp() where id=$1 and deadline>clock_timestamp()", [m.id]);

  if (m.phase === 'finished') {
    await sleep(2500);
    await shot(tv, `tv_${label}`);
    for (const [i, p] of phones.entries()) if (i < 2) await shot(p, `movil${i}_${label}`);
    break;
  }
  if (m.phase === 'ball') {
    if (first) {
      await sleep(1800);
      await shot(tv, `tv_${label}`);
      const dropper = phoneOf(m.ball.dropper);
      await dropper.waitForSelector('text=¡Suelta la bola!', { timeout: 15000 }).catch(() => log('sin botón de soltar'));
      await shot(dropper, `movil_${label}_suelta`);
      await dropper.getByRole('button', { name: '¡Suelta la bola!' }).click({ force: true, timeout: 5000 }).catch(e => log('click', e.message.split('\n')[0]));
    }
    await sleep(400);
    continue;
  }
  if (m.phase === 'drop') {
    if (first && m.drop_no === 1 && FORCE[m.stage_no - 1]) {
      const target = FORCE[m.stage_no - 1];
      await q("update game_private.fiesta_matches set ball=ball||jsonb_build_object('target',$2::text,'slot',$3::int) where id=$1",
        [m.id, target, ['respondelo','doble','adivinalo','mentiroso','rebote','dibujalo'].indexOf(target)]);
    }
    if (first) {
      await sleep(2300); await shot(tv, `tv_${label}_cayendo`);
      await sleep(3600); await shot(tv, `tv_${label}_casilla`);
      await expire();
    }
    await sleep(400);
    continue;
  }
  if (STOP && m.phase === 'playing' && m.stage_no >= STOP) break;
  if (m.phase === 'playing') {
    const [st] = await q('select * from game_private.fiesta_stages where match_id=$1 and stage_no=$2', [m.id, m.stage_no]);
    if (!st?.child_id) { await sleep(400); continue; }
    if (!stageShots.has(st.id)) {
      stageShots.add(st.id);
      await sleep(4500);
      await shot(tv, `tv_${label}_${st.mode}`);
      await shot(phones[0], `movil0_${label}_${st.mode}`);
      if (reloads === 0) {
        // Recarga a mitad de minijuego: TV y un móvil vuelven exactamente donde estaban.
        reloads++;
        await tv.reload(); await phones[1].reload();
        await sleep(6000);
        await shot(tv, `tv_${label}_${st.mode}_tras_recarga`);
        await shot(phones[1], `movil1_${label}_${st.mode}_tras_recarga`);
      }
    }
    await driveChild(st);
    await sleep(250);
    continue;
  }
  if (m.phase === 'final_vote' && first) {
    await sleep(1500);
    await shot(tv, `tv_${label}`);
    await shot(phones[0], `movil0_${label}`);
    for (const p of phones) {
      const option = p.locator('button[class*="option"]').first();
      if (await option.count()) await option.click().catch(() => {});
    }
    await sleep(1500);
    await shot(phones[0], `movil0_${label}_votado`);
    continue;
  }
  if (first) {
    if (m.phase === 'surprise') { await sleep(800); await shot(tv, `tv_${label}_${m.ball.target}_rebota`); }
    const wait = { countdown: 1500, howto: 4300, welcome: 3500, parade: 2500, rules: 3000, surprise: 1400, announce: 3200, standings: 3500,
      final_intro: 3000, final_show: 9500, final_reveal: 3500, podium: 13500, awards: 6000 }[m.phase] ?? 2500;
    await sleep(wait);
    if (SHOTS === 'all' || ['countdown', 'howto', 'welcome', 'parade', 'rules', 'standings', 'podium', 'awards'].includes(m.phase)) {
      await shot(tv, `tv_${label}`);
      await shot(phones[0], `movil0_${label}`);
    }
    if (m.phase === 'standings') {
      await sleep(7500);
      await shot(tv, `tv_${label}_tabla`);
    }
    if (m.phase === 'surprise' || m.phase === 'announce') await shot(phones[0], `movil0_${label}`);
    if (m.phase === 'countdown') { await sleep(3000); await shot(tv, `tv_${label}_a_jugar`); }
    if (m.phase === 'parade') { await sleep(2600); await shot(phones[1], `movil1_${label}_presentado`); }
    await expire();
  }
  await sleep(300);
}

async function driveChild(st) {
  if (st.mode === 'respondelo') {
    const [run] = await q(`select r.phase,r.step,r.active_duel_id,g.round_number,g.phase_version from public.match_runs r
      join public.games g on g.id=r.game_id where g.id=$1`, [st.child_id]);
    if (!run || run.phase === 'finished') return;
    if (run.phase === 'answering') {
      const rows = await q(`select d.id,d.round_number,p.user_id from public.duels d join public.players p on p.id in (d.player_a_id,d.player_b_id)
        where d.game_id=$1 and d.round_number=$2 and d.answer_turn=$3
          and not exists(select from public.answers a where a.duel_id=d.id and a.player_id=p.id)`, [st.child_id, run.round_number, run.step]);
      const jokes = ['Un calcetín con ansiedad', 'Mi suegra en patinete', 'Pedirle perdón al wifi', 'Un pulpo en una entrevista', 'Dormir en la bañera'];
      for (const [i, r] of rows.entries()) {
        const t = jokes[(i + run.step) % jokes.length];
        await as(r.user_id, 'match_submit', [r.id, 'answer', r.round_number === 3 ? JSON.stringify([t, t + ' otra vez', 'y ' + t.toLowerCase()]) : t]);
      }
    }
    if (run.phase === 'voting' && run.active_duel_id) {
      for (const [i, p] of players.entries()) await as(p.user_id, 'match_submit', [run.active_duel_id, 'vote', i % 3 ? 'A' : 'B']);
    }
    await db.query("update public.games set phase_deadline=clock_timestamp()-interval '1 second' where id=$1 and phase_deadline is not null", [st.child_id]);
    await db.query("update public.duels set phase_started_at=least(phase_started_at,clock_timestamp()-interval '2 seconds'),phase_deadline=clock_timestamp()-interval '1 second' where game_id=$1 and status='answering'", [st.child_id]);
    await db.query(`update public.duel_voting v set opened_at=least(v.opened_at,clock_timestamp()-interval '2 seconds'),deadline=clock_timestamp()-interval '1 second'
      from public.duels d where d.id=v.duel_id and d.game_id=$1 and v.outcome is null and v.deadline is not null`, [st.child_id]);
    await sleep(900);
    return;
  }
  if (st.mode === 'adivinalo') {
    const [m] = await q('select phase,question_number from game_private.quiz_matches where id=$1', [st.child_id]);
    if (m.phase === 'finished') return;
    if (m.phase === 'answering') {
      const [qq] = await q(`select q.type,a.solution from game_private.quiz_schedule s join public.quiz_questions q on q.id=s.question_id
        join game_private.quiz_answers a on a.question_id=q.id where s.match_id=$1 and s.position=$2`, [st.child_id, m.question_number]);
      for (const [i, p] of players.entries()) {
        let answer = qq.solution;
        if (i % 2) answer = qq.type === 'number' ? qq.solution * 3 + 7 : qq.type === 'choice4' ? (qq.solution + 1) % 4
          : qq.type === 'truefalse' ? !qq.solution : [...qq.solution].reverse();
        await as(p.user_id, 'quiz_submit_answer', [st.child_id, m.question_number, JSON.stringify(answer)]);
      }
    }
    await sleep(700);
    await db.query("update game_private.quiz_matches set phase_deadline=clock_timestamp()-interval '1 second' where id=$1", [st.child_id]);
    await db.query("update game_private.quiz_schedule set opened_at=least(opened_at,clock_timestamp()-interval '2 seconds'),deadline=clock_timestamp()-interval '1 second' where match_id=$1 and revealed_at is null and deadline is not null", [st.child_id]);
    return;
  }
  if (st.mode === 'dibujalo') {
    // Dibújalo (duelos): todos entregan sus dibujos y los demás votan (pares A, impares B).
    const sv = await as(host, 'sketch_state', [room.id]);
    if (!sv || sv.phase === 'finished') return;
    const stroke = [{ ink: 'negro', width: 'medio', erase: false, points: [[100, 100], [300, 300], [500, 120]] }];
    for (const [i, p] of players.entries()) {
      const pv = await as(p.user_id, 'sketch_state', [room.id]);
      if (!pv || pv.failed) continue;
      if (sv.phase === 'draw') for (const task of pv.tasks ?? []) if (!task.confirmed)
        await as(p.user_id, 'sketch_send', [st.child_id, sv.version, 'confirm', JSON.stringify({ number: task.number, strokes: stroke }), 2]);
      if (sv.phase === 'vote' && !pv.excluded && !pv.voted)
        await as(p.user_id, 'sketch_send', [st.child_id, sv.version, 'vote', JSON.stringify(i % 2 ? 'B' : 'A'), 1]);
    }
    await sleep(500);
    if (!['vote', 'draw'].includes(sv.phase)) await db.query("update game_private.sketch_matches set deadline=clock_timestamp()-interval '1 second' where id=$1 and version=$2", [st.child_id, sv.version]);
    return;
  }
  // Mentiroso: cada uno escribe una mentira; la mitad encuentra la verdad y la otra mitad cae en una mentira.
  const lv = await as(host, 'lie_state', [room.id]);
  if (!lv || lv.phase === 'finished') return;
  for (const [i, p] of players.entries()) {
    const pv = await as(p.user_id, 'lie_state', [room.id]);
    if (!pv || pv.failed) continue;
    if (lv.phase === 'write' && pv.prompt && !pv.my_lie)
      await as(p.user_id, 'lie_send', [st.child_id, lv.version, 'lie', JSON.stringify(['Un pingüino', 'En 1912', 'Los vikingos', 'Tres semanas', 'El queso', 'Ochenta y dos'][i % 6] + (i >= 6 ? ' ' + i : ''))]);
    else if (lv.phase === 'vote' && !pv.excluded && !pv.voted && pv.options?.length) {
      const [truth] = await q('select id from game_private.lie_options where match_id=$1 and number=$2 and truth', [st.child_id, lv.number]);
      const pick = i % 2 === 0 ? truth.id : pv.options.find(o => o.id !== truth.id && !o.mine)?.id;
      if (pick) await as(p.user_id, 'lie_send', [st.child_id, lv.version, 'vote', JSON.stringify(pick)]);
    }
  }
  await sleep(500);
  if (!['vote', 'write'].includes(lv.phase)) await db.query("update game_private.lie_matches set deadline=clock_timestamp()-interval '1 second' where id=$1 and version=$2", [st.child_id, lv.version]);
}

const [m] = await q('select * from game_private.fiesta_matches where room_id=$1 order by created_at desc limit 1', [room.id]);
const stages = await q('select stage_no,mode,doubled,skipped from game_private.fiesta_stages where match_id=$1 order by 1', [m.id]);
const awards = await q('select award,count(*)::int n from game_private.fiesta_awards where match_id=$1 group by 1', [m.id]);
const stars = await q('select p.display_name,sum(s.stars)::int stars from game_private.fiesta_stars s join public.players p on p.id=s.player_id where s.match_id=$1 group by 1 order by 2 desc', [m.id]);
fs.writeFileSync(`${OUT}/auditoria.json`, JSON.stringify({ problems, pendingVoices: [...pendingVoices].sort(), audited }, null, 2));
const summary = { players: N, image_problems: problems.length, screens_audited: audited.length, phase: m.phase, seconds: Math.round((Date.now() - started) / 1000), stages, surprises: m.surprises,
  final_categories: m.final_categories, awards, stars, errors };
fs.writeFileSync(`${OUT}/resumen.json`, JSON.stringify(summary, null, 2));
clearInterval(watcher); console.log('perdidos:', lost.length); { const total = Object.values(requests).reduce((a, b) => a + b, 0); console.log('peticiones:', total, 'por segundo:', (total / ((Date.now() - startedAt) / 1000)).toFixed(1), JSON.stringify(Object.entries(requests).sort((a, b) => b[1] - a[1]).slice(0, 12))); } console.log(JSON.stringify(summary));
if (VIDEO) { const video = tv.video(); await tvContext.close(); fs.writeFileSync(`${OUT}/timeline.json`, JSON.stringify({ video: await video.path(), timeline }, null, 2)); }
await browser.close();
await db.end();
if (problems.length || errors.length) { console.error('RECURSOS CON FALLOS', JSON.stringify(problems.slice(0, 20))); process.exitCode = 1; }
