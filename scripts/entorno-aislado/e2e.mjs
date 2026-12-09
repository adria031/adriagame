// End-to-end Dibújalo run against the local isolated stack.
// Usage: node e2e.mjs <players> <outdir> [--fast]
import { chromium } from '/home/claude/adriagame_d/node_modules/playwright/index.mjs';
import pg from 'pg';
import fs from 'node:fs';

const N = Number(process.argv[2] || 4);
const OUT = process.argv[3] || '/tmp/e2e';
const FAST = process.argv.includes('--fast');
const BASE = process.env.BASE || 'http://localhost:5173';
const arg = (k, d) => (process.argv.find(a => a.startsWith('--' + k + '=')) || '').split('=')[1] || d;
const [TVW, TVH] = arg('tv', '1920x1080').split('x').map(Number);
const [PW, PH] = arg('phone', '390x844').split('x').map(Number);
const LONG = process.argv.includes('--long');
const L60 = (s) => (s + ' ' + 'con muchísimo detalle y mucha gracia').slice(0, 60);
fs.mkdirSync(OUT, { recursive: true });
const db = new pg.Pool({ host: '/tmp', port: 54322, user: 'postgres', database: 'adria' });
const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);
const sleep = (ms) => new Promise(r => setTimeout(r, ms));

const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome', args: ['--autoplay-policy=no-user-gesture-required'] });
const tvContext = await browser.newContext({ viewport: { width: TVW, height: TVH } });
const tv = await tvContext.newPage();
const errors = [];
tv.on('pageerror', e => errors.push('TV: ' + e.message));
await tv.goto(BASE + '/');
await tv.waitForSelector('a[aria-label="Abrir el acceso de jugadores"]', { timeout: 30000 });
const joinUrl = await tv.getAttribute('a[aria-label="Abrir el acceso de jugadores"]', 'href');
const code = joinUrl.split('/').pop();
log('room', code);
await tv.screenshot({ path: `${OUT}/tv_00_lobby_vacio.png` });

const phones = [];
const names = ['Lucía', 'Marcos', 'Carmen', 'Javi', 'Sofía', 'Pablo', 'Irene', 'Dani'];
for (let i = 0; i < N; i++) {
  const ctx = await browser.newContext({ viewport: { width: PW, height: PH }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
  const page = await ctx.newPage();
  page.on('pageerror', e => errors.push(`P${i}: ` + e.message));
  await page.goto(BASE + '/play/' + code);
  await page.waitForSelector('#playerName', { timeout: 30000 });
  await page.fill('#playerName', names[i]);
  const picks = page.locator('label[data-occupied="false"] input[name="character"]');
  await picks.first().waitFor({ timeout: 15000 });
  await picks.nth(0).check({ force: true });
  await page.locator('button[type="submit"]').click();
  phones.push(page);
  log('joined', names[i]);
  if (i === 0) await page.screenshot({ path: `${OUT}/movil_00_espera.png` });
}
// Lobby refresh may take up to 15 s without realtime.
await tv.waitForFunction(n => document.querySelectorAll('[class*="lobbyPlayers"] > div').length >= n, N, { timeout: 40000 });
await tv.screenshot({ path: `${OUT}/tv_01_lobby_${N}j.png` });
await tv.getByRole('button', { name: /Dibújalo/ }).click();
log('launched');

const expire = async () => db.query(`update game_private.draw_matches set deadline=now()-interval '1 second'
  where room_id=(select id from public.rooms where code=$1) and finished_at is null`, [code]);
const phase = async () => (await db.query(`select phase,step,active_chain,version from game_private.draw_matches
  where room_id=(select id from public.rooms where code=$1) order by created_at desc limit 1`, [code])).rows[0];
async function waitPhase(target, timeout = 60000) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    const p = await phase();
    if (p && (Array.isArray(target) ? target.includes(p.phase) : p.phase === target)) return p;
    await sleep(300);
  }
  throw new Error('timeout waiting ' + target + ' now ' + JSON.stringify(await phase()));
}
const shots = new Set();
async function shot(page, name) { if (shots.has(name)) return; shots.add(name); await page.screenshot({ path: `${OUT}/${name}.png` }); }

async function drawSomething(page, seed) {
  const surface = page.locator('[aria-label="Lienzo táctil"]');
  await surface.waitFor({ timeout: 20000 });
  const box = await surface.boundingBox();
  const colors = ['rojo', 'azul', 'verde', 'naranja', 'morado', 'negro'];
  for (let s = 0; s < 4; s++) {
    await page.getByRole('button', { name: colors[(seed + s) % colors.length], exact: true }).click();
    const cx = box.x + box.width * (0.25 + 0.15 * s), cy = box.y + box.height * 0.5;
    await page.mouse.move(cx, cy);
    await page.mouse.down();
    for (let k = 0; k <= 24; k++) {
      const a = (k / 24) * Math.PI * 2;
      await page.mouse.move(cx + Math.cos(a) * box.width * 0.12, cy + Math.sin(a * (s + 1)) * box.height * 0.25);
    }
    await page.mouse.up();
  }
}

await waitPhase('intro');
await shot(tv, 'tv_02_intro');
await waitPhase('phrase', 30000);
const phrases = ['Un pulpo haciendo la declaración de la renta', 'Una abuela haciendo surf en una paella',
  'Un dinosaurio en una boda', 'Un gato pilotando un avión', 'Una patata en el gimnasio',
  'Un robot regando plantas', 'Un pingüino en la playa', 'Una vaca en el metro'];
for (const [i, page] of phones.entries()) {
  await page.waitForSelector('#draw-turn-text', { timeout: 20000 });
  if (i === 0) { await shot(page, 'movil_01_frase'); await page.getByRole('button', { name: /Sorpréndeme/ }).click(); }
  else await page.fill('#draw-turn-text', LONG ? L60(phrases[i]) : phrases[i]);
  if (i === 1) continue; // este jugador no envía: debe usarse comodín
  await page.getByRole('button', { name: /^Enviar/ }).click();
}
await shot(tv, 'tv_03_frase_progreso');
await expire();
const total = N >= 6 ? 6 : 4;
for (let step = 1; step < total; step++) {
  const p = await waitPhase(step % 2 ? 'drawing' : 'description');
  log('step', step, p.phase);
  for (const [i, page] of phones.entries()) {
    if (p.phase === 'drawing') {
      await drawSomething(page, i + step);
      if (i === 0 && step === 1) await shot(page, 'movil_02_dibujo');
      if (i === 2 && step === 1) { await sleep(5600); continue; } // solo borrador autoguardado
      await page.getByRole('button', { name: '¡Listo!' }).click();
    } else {
      await page.waitForSelector('#draw-turn-text', { timeout: 20000 });
      const d = ['Un pulpo contable', 'Señora en una sartén', 'Un lagarto con traje', 'Gato con gafas',
        'Patata fuerte', 'Robot jardinero', 'Pájaro con frío', 'Vaca viajera'][i];
      await page.fill('#draw-turn-text', LONG ? L60(d) : d);
      if (i === 0) await shot(page, 'movil_03_describir');
      await page.getByRole('button', { name: /^Enviar/ }).click();
    }
  }
  if (step === 1) await shot(tv, 'tv_04_dibujando');
  await expire();
}
await waitPhase('titles');
for (const [i, page] of phones.entries()) {
  const inputs = page.locator('form input[maxlength="60"]');
  await inputs.first().waitFor({ timeout: 20000 });
  const n = await inputs.count();
  for (let k = 0; k < n; k++) { const t = ['Un pez con corbata', 'La abuela vikinga', 'Fiesta en el zoo', 'Un cohete de queso'][(i + k) % 4] + ' ' + (i + 1) + (k ? 'b' : 'a'); await inputs.nth(k).fill(LONG ? L60(t) : t); }
  if (i === 0) await shot(page, 'movil_04_titulos');
  await page.getByRole('button', { name: /Enviar títulos/ }).click();
}
await shot(tv, 'tv_05_titulos');
for (let chain = 0; chain < N; chain++) {
  await waitPhase('preview');
  await sleep(1500);
  await shot(tv, 'tv_06_dibujo_final');
  await waitPhase('vote', 20000);
  await sleep(800);
  await shot(tv, 'tv_07_votacion');
  for (const [i, page] of phones.entries()) {
    const options = page.locator('button[aria-label^="Opción"]');
    if (await options.count() === 0) { await sleep(400); }
    if (await options.count() === 0) { await shot(page, 'movil_05b_excluido'); continue; }
    if (i === 0 || chain === 0) await shot(page, 'movil_05_votacion');
    await options.nth((i + chain) % (await options.count())).click();
  }
  await waitPhase('reveal', 30000);
  await sleep(1200);
  await shot(tv, 'tv_08_revelacion');
  await shot(phones[0], 'movil_06_resultado');
  await waitPhase('chain', 15000);
  for (let s = 0; s < total; s++) { await sleep(1300); if (chain === 0) await shot(tv, `tv_09_cadena_paso${s}`); }
  if (FAST) await expire();
}
await waitPhase('scores', 60000);
await sleep(1500);
await shot(tv, 'tv_10_clasificacion');
await shot(phones[0], 'movil_07_clasificacion');
await waitPhase('finished', 30000);
await sleep(2000);
await shot(tv, 'tv_11_podio');
await shot(phones[0], 'movil_08_final');
const AFTER = (process.argv.find(a => a.startsWith('--after=')) || '').slice(8);
if (AFTER === 'rematch') {
  await tv.getByRole('button', { name: 'Campeonato' }).click();
  await sleep(1500); await shot(tv, 'tv_12_campeonato');
  await tv.getByRole('button', { name: 'Volver al podio' }).click();
  await tv.getByRole('button', { name: 'Revancha' }).click();
  await waitPhase('intro', 30000);
  const n = (await db.query(`select count(*)::int n from game_private.draw_matches where room_id=(select id from public.rooms where code=$1)`, [code])).rows[0].n;
  log('rematch ok, matches in room:', n);
  if (n !== 2) throw new Error('rematch did not create a second match');
}
if (AFTER.startsWith('switch')) {
  await tv.getByRole('button', { name: 'Cambiar de juego' }).click();
  await tv.waitForSelector('a[aria-label="Abrir el acceso de jugadores"]', { timeout: 30000 });
  await sleep(1500); await shot(tv, 'tv_12_vuelta_sala');
  const target = AFTER === 'switch-quiz' ? /Adivínalo/ : /Respóndelo/;
  await tv.waitForFunction(() => [...document.querySelectorAll('button')].some(b => /Adivínalo/.test(b.textContent) && !b.disabled), null, { timeout: 40000 });
  await tv.getByRole('button', { name: target }).click();
  await sleep(9000);
  await shot(tv, 'tv_13_' + AFTER);
  await shot(phones[0], 'movil_09_' + AFTER);
  await sleep(18000); await shot(phones[0], 'movil_10_' + AFTER + '_despues');
  const mode = (await db.query(`select active_mode,status from public.rooms where code=$1`, [code])).rows[0];
  log('after switch room', JSON.stringify(mode));
  if (mode.status !== 'playing') throw new Error('new mode did not start');
}
const ranking = (await db.query(`select display_name,points from game_private.draw_players dp join game_private.draw_matches m on m.id=dp.match_id
  where m.room_id=(select id from public.rooms where code=$1) order by m.created_at desc, points desc limit $2`, [code, N])).rows;
log('ranking', JSON.stringify(ranking));
log('errors', JSON.stringify(errors));
fs.writeFileSync(`${OUT}/result.json`, JSON.stringify({ code, N, ranking, errors }, null, 1));
await browser.close();
await db.end();
