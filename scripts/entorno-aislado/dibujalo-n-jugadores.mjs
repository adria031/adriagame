// Partida real de Dibújalo con un árbol de Navidad dibujado con trazos del juego; captura la TV en la
// votación y en la revelación para el vídeo de presentación.
import { chromium } from '/home/claude/adriagame_d/node_modules/playwright/index.mjs';
import pg from 'pg';
import fs from 'node:fs';
const OUT = process.argv[2]; const N = Number(process.argv[3] || 4); fs.mkdirSync(OUT, { recursive: true });
const db = new pg.Pool({ host: '/tmp', port: 54322, user: 'postgres', database: 'adria' });
const q = async (sql, p = []) => (await db.query(sql, p)).rows;
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function as(user, fn, args = []) {
  const c = await db.connect();
  try {
    await c.query('begin'); await c.query("select set_config('request.jwt.claims',$1,true)", [JSON.stringify({ sub: user, role: 'authenticated' })]);
    await c.query('set local role authenticated');
    const v = (await c.query('select public.' + fn + '(' + args.map((_, i) => '$' + (i + 1)).join(',') + ') as value', args)).rows[0].value;
    await c.query('commit'); return v;
  } catch (e) { await c.query('rollback'); return { failed: e.message }; } finally { c.release(); }
}
// ── árbol de Navidad en coordenadas 0..1000 ──
const S = [];
const add = (ink, width, pts) => S.push({ ink, width, erase: false, points: pts.map(([x, y]) => [Math.round(x), Math.round(y)]) });
function tri(cx, top, half, bottom) {
  add('verde', 'grueso', [[cx, top], [cx + half, bottom], [cx - half, bottom], [cx, top]]);
  const fill = [];
  for (let y = top + 18; y < bottom - 6; y += 16) {
    const w = (y - top) / (bottom - top) * half - 12;
    fill.push(...((fill.length / 2) % 2 ? [[cx + w, y], [cx - w, y]] : [[cx - w, y], [cx + w, y]]));
  }
  add('verde', 'grueso', fill);
}
tri(500, 170, 150, 420); tri(500, 300, 210, 590); tri(500, 440, 270, 780);
add('marron', 'grueso', [[455, 790], [545, 790], [545, 900], [455, 900], [455, 790]]);
const trunk = []; for (let y = 800; y < 895; y += 14) trunk.push([465, y], [535, y]); add('marron', 'grueso', trunk);
const star = []; for (let i = 0; i <= 10; i++) { const r = i % 2 ? 30 : 70, a = Math.PI * i / 5 - Math.PI / 2; star.push([500 + r * Math.cos(a), 160 + r * Math.sin(a) * 1.25]); }
add('amarillo', 'grueso', star); add('amarillo', 'grueso', [[480, 150], [520, 150], [500, 190], [490, 140], [510, 175]]);
const garland = (y0, y1, x0, x1) => { const p = []; for (let i = 0; i <= 20; i++) { const t = i / 20; p.push([x0 + (x1 - x0) * t, y0 + (y1 - y0) * t + 18 * Math.sin(t * Math.PI * 3)]); } add('amarillo', 'medio', p); };
garland(330, 380, 420, 600); garland(480, 540, 360, 650); garland(640, 700, 300, 700);
const ball = (x, y, ink) => { const p = []; for (let i = 0; i <= 16; i++) { const a = i / 16 * Math.PI * 2; p.push([x + 20 * Math.cos(a), y + 26 * Math.sin(a)]); } add(ink, 'grueso', p); add(ink, 'grueso', [[x - 8, y], [x + 8, y], [x, y - 10], [x, y + 10]]); };
[[470, 270, 'rojo'], [545, 360, 'azul'], [420, 450, 'rosa'], [580, 500, 'naranja'], [400, 610, 'rojo'], [520, 600, 'cian'], [640, 640, 'rosa'], [330, 730, 'azul'], [480, 730, 'naranja'], [660, 740, 'rojo']].forEach(([x, y, c]) => ball(x, y, c));
for (const [x, y] of [[150, 200], [820, 260], [200, 520], [860, 560], [120, 820], [880, 860]]) add('azul', 'medio', [[x - 14, y], [x + 14, y], [x, y], [x, y - 14], [x, y + 14]]);
fs.writeFileSync(OUT + '/arbol.json', JSON.stringify(S));
const strokes = JSON.stringify(S);

const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome' });
const tv = await (await browser.newContext({ viewport: { width: 1920, height: 1080 } })).newPage();
await tv.goto('http://localhost:5173/');
await tv.waitForSelector('a[aria-label="Abrir el acceso de jugadores"]', { timeout: 30000 });
const code = (await tv.getAttribute('a[aria-label="Abrir el acceso de jugadores"]', 'href')).split('/').pop();
const names = ['Lucía', 'Marcos', 'Carmen', 'Javi', 'Sofía', 'Pablo', 'Irene', 'Dani', 'Alba', 'Hugo', 'Nerea', 'Óscar', 'Lola', 'Raúl', 'Vega', 'Teo'];
const phones = [];
for (let i = 0; i < N; i++) {
  const p = await (await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 })).newPage();
  await p.goto('http://localhost:5173/play/' + code); await p.waitForSelector('#playerName');
  await p.fill('#playerName', names[i]); await p.locator('label[data-occupied="false"] input[name="character"]').first().check({ force: true });
  await p.locator('button[type="submit"]').click(); phones.push(p);
}
await tv.waitForFunction(n => document.querySelectorAll('[class*="lobbyPlayers"] > div').length >= n, N, { timeout: 40000 });
await sleep(2000);
const [room] = await q('select id, host_user_id from public.rooms where code=$1', [code]);
const players = await q("select id,user_id from public.players where room_id=$1 and status='active' order by joined_at", [room.id]);
await tv.getByRole('button', { name: /Dibújalo/ }).click();
const phrases = Array.from({ length: N }, (_, i) => 'Un árbol de Navidad bailando ' + (i + 1));
const titles = ['Un pino que se fue de fiesta', 'La lámpara de mi abuela', 'Un cactus muy elegante', 'Un brócoli con luces'];
let shotGuess = false, shotTitles = false, shotVote = false, shotReveal = false, shotRoster = false, shotScores = false, last = '';
const errors = []; tv.on('pageerror', e => errors.push(e.message));
for (let k = 0; k < 900; k++) {
  const [m] = await q('select id, phase, version, active_chain from game_private.draw_matches where room_id=$1 order by created_at desc limit 1', [room.id]);
  if (!m) { await sleep(300); continue; }
  if (m.phase !== last) { console.log(m.phase, m.active_chain); last = m.phase; }
  if (m.phase === 'finished') { await sleep(3000); await tv.screenshot({ path: OUT + '/tv_final.png' }); break; }
  if (m.phase === 'phrase' && !shotRoster) { await sleep(2500); await tv.screenshot({ path: OUT + '/tv_jugadores.png' }); shotRoster = true; }
  if (m.phase === 'scores' && !shotScores) { await sleep(2500); await tv.screenshot({ path: OUT + '/tv_puntos.png' }); shotScores = true; }
  for (const [i, p] of players.entries()) {
    const pv = await as(p.user_id, 'draw_state', [room.id]);
    if (!pv || pv.failed) continue;
    if (['phrase', 'description'].includes(m.phase) && !pv.assignment?.confirmed)
      await as(p.user_id, 'draw_send', [m.id, m.version, 'confirm', JSON.stringify(m.phase === 'phrase' ? phrases[i] : 'Un árbol de Navidad muy feliz'), 1]);
    else if (m.phase === 'drawing' && !pv.assignment?.confirmed) await as(p.user_id, 'draw_send', [m.id, m.version, 'confirm', strokes, 1]);
    else if (m.phase === 'titles' && pv.titles?.some(t => !t.text)) {
      if (i === 0 && !shotTitles) { await sleep(1500); await phones[0].screenshot({ path: OUT + '/movil0_respuestas.png' }); shotTitles = true; }
      const answers = [];
      for (const [j, t] of pv.titles.entries()) {
        const [o] = await q(`select body#>>'{}' b from game_private.draw_turns where match_id=$1 and chain=$2 and step=0`, [m.id, t.chain]);
        answers.push({ chain: t.chain, text: i === 0 ? o.b.toLowerCase() : titles[(i + j) % 4] });
      }
      await as(p.user_id, 'draw_send', [m.id, m.version, 'titles', JSON.stringify(answers), 1]);
    }
  }
  if (m.phase === 'vote' && !shotGuess) {
    const pv0 = await as(players[0].user_id, 'draw_state', [room.id]);
    if (pv0?.guessed) { await sleep(2500); await phones[0].screenshot({ path: OUT + '/movil0_adivinada.png' }); shotGuess = true; }
  }
  if (m.phase === 'vote' && !shotVote) {
    await sleep(3500); await tv.screenshot({ path: OUT + '/tv_votacion.png' }); shotVote = true;
    for (const [i, ph] of phones.slice(0, 3).entries()) await ph.screenshot({ path: OUT + '/movil' + i + '_votacion.png' });
  }
  if (m.phase === 'vote') {
    for (const [i, p] of players.entries()) {
      const pv = await as(p.user_id, 'draw_state', [room.id]);
      const free = (pv?.options ?? []).filter(o => !o.mine);
      if (free.length && !pv.excluded) await as(p.user_id, 'draw_send', [m.id, m.version, 'vote', JSON.stringify(free[i % free.length].id), 1]);
    }
  }
  if (m.phase === 'reveal' && !shotReveal) { await sleep(2600); await tv.screenshot({ path: OUT + '/tv_revelacion.png' }); shotReveal = true; }
  await db.query("update game_private.draw_matches set deadline=clock_timestamp()-interval '1 second' where id=$1 and version=$2", [m.id, m.version]);
  await sleep(600);
}
console.log(JSON.stringify({ N, shotRoster, shotVote, shotReveal, shotScores, errors }));
await browser.close(); await db.end();
