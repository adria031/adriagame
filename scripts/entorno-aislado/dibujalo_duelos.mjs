// Partida real del nuevo Dibújalo desde la sala: la tele pulsa «Dibújalo», los móviles dibujan con el dedo y votan.
// Uso: node dibujalo_duelos.mjs <carpeta> [jugadores]
import { chromium } from '/home/claude/adriagame_d/node_modules/playwright/index.mjs';
import pg from 'pg';
import fs from 'node:fs';
const OUT = process.argv[2]; const N = Number(process.argv[3] || 5); fs.mkdirSync(OUT, { recursive: true });
const db = new pg.Pool({ host: '/tmp', port: 54322, user: 'postgres', database: 'adria' });
const q = async (sql, p = []) => (await db.query(sql, p)).rows;
const sleep = ms => new Promise(r => setTimeout(r, ms));
const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome' });
const tv = await (await browser.newContext({ viewport: { width: 1920, height: 1080 } })).newPage();
const errors = [];
tv.on('pageerror', e => errors.push('tv ' + e.message));
await tv.goto('http://localhost:5173/');
await tv.waitForSelector('a[aria-label="Abrir el acceso de jugadores"]', { timeout: 30000 });
const code = (await tv.getAttribute('a[aria-label="Abrir el acceso de jugadores"]', 'href')).split('/').pop();
const names = ['Lucía', 'Marcos', 'Carmen', 'Javi', 'Sofía', 'Pablo', 'Irene', 'Dani'];
const phones = [];
for (let i = 0; i < N; i++) {
  const p = await (await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 })).newPage();
  p.on('pageerror', e => errors.push('móvil ' + i + ' ' + e.message));
  await p.goto('http://localhost:5173/play/' + code); await p.waitForSelector('#playerName');
  await p.fill('#playerName', names[i]); await p.locator('label[data-occupied="false"] input[name="character"]').first().check({ force: true });
  await p.locator('button[type="submit"]').click(); phones.push(p);
}
await tv.waitForFunction(n => document.querySelectorAll('[class*="lobbyPlayers"] > div').length >= n, N, { timeout: 40000 });
await sleep(1500);
await tv.screenshot({ path: OUT + '/00_sala.png', type: 'jpeg', quality: 85 });
await tv.getByRole('button', { name: /Dibújalo/ }).click();
const [room] = await q('select id from public.rooms where code=$1', [code]);
const state = async () => (await q('select * from game_private.sketch_matches where room_id=$1 order by created_at desc limit 1', [room.id]))[0];
const waitPhase = async (phase, number) => { for (let k = 0; k < 160; k++) { const m = await state(); if (m && m.phase === phase && (!number || m.duel_number === number)) return m; await sleep(250); } throw Error('no llegó ' + phase + ' ' + (number ?? '')); };
let m = await waitPhase('intro'); await sleep(2500);
await tv.screenshot({ path: OUT + '/01_intro.png', type: 'jpeg', quality: 85 });
// Dibuja con el dedo: unos trazos distintos según el jugador.
async function sketch(p, seed) {
  const canvas = p.locator('canvas').first();
  await canvas.waitFor({ timeout: 15000 });
  const box = await canvas.boundingBox();
  for (let s = 0; s < 3; s++) {
    const x0 = box.x + box.width * (0.2 + 0.2 * s), y0 = box.y + box.height * (0.3 + ((seed + s) % 3) * 0.15);
    await p.mouse.move(x0, y0); await p.mouse.down();
    for (let k = 1; k <= 8; k++) await p.mouse.move(x0 + k * box.width * 0.03, y0 + Math.sin(k + seed) * box.height * 0.12);
    await p.mouse.up();
  }
}
for (const round of [1, 2]) {
  m = await waitPhase('draw'); await sleep(2500);
  await tv.screenshot({ path: OUT + `/r${round}_a_dibujar_tv.png`, type: 'jpeg', quality: 85 });
  for (const [i, p] of phones.entries()) {
    for (let task = 0; task < 2; task++) {
      const done = await p.getByText(/¡Dibujos? entregados?!/).count();
      if (done) break;
      await sketch(p, i + task + round);
      if (round === 1 && i === 1) await p.screenshot({ path: OUT + `/r1_b_movil_dibuja_${task}.png`, type: 'jpeg', quality: 85 });
      await p.getByRole('button', { name: '¡Listo!' }).click();
      await sleep(900);
    }
  }
  await phones[0].screenshot({ path: OUT + `/r${round}_c_movil_entregado.png`, type: 'jpeg', quality: 85 });
  const duels = await q('select number, player_a, player_b from game_private.sketch_duels where match_id=$1 and round=$2 order by number', [m.id, round]);
  const players = await q('select id from public.players where room_id=$1 order by joined_at', [room.id]);
  for (const [k, duel] of duels.entries()) {
    m = await waitPhase('vote', duel.number); await sleep(1800);
    if (k === 0) await tv.screenshot({ path: OUT + `/r${round}_d_duelo_tv.png`, type: 'jpeg', quality: 85 });
    let voter = 0;
    for (const [i, p] of phones.entries()) {
      if ([duel.player_a, duel.player_b].includes(players[i].id)) { if (k === 0 && round === 1) await p.screenshot({ path: OUT + '/r1_e_movil_autor.png', type: 'jpeg', quality: 85 }); continue; }
      const button = p.getByRole('button', { name: voter++ % 3 === 2 ? 'Votar el dibujo B' : 'Votar el dibujo A' });
      await button.waitFor({ timeout: 10000 });
      if (k === 0 && round === 1 && voter === 1) await p.screenshot({ path: OUT + '/r1_f_movil_vota.png', type: 'jpeg', quality: 85 });
      await button.click();
    }
    m = await waitPhase('reveal', duel.number); await sleep(2000);
    if (k === 0) { await tv.screenshot({ path: OUT + `/r${round}_g_resultado_tv.png`, type: 'jpeg', quality: 85 });
      const author = phones[players.findIndex(p => p.id === duel.player_a)];
      await author.screenshot({ path: OUT + `/r${round}_h_movil_puntos.png`, type: 'jpeg', quality: 85 }); }
    await q('update game_private.sketch_matches set deadline=now() where id=$1', [m.id]);
  }
  m = await waitPhase('scores'); await sleep(2500);
  if (round === 1) await tv.screenshot({ path: OUT + '/r1_i_marcador.png', type: 'jpeg', quality: 85 });
  await q('update game_private.sketch_matches set deadline=now() where id=$1', [m.id]);
}
m = await waitPhase('finished'); await sleep(4000);
await tv.screenshot({ path: OUT + '/90_podio.png', type: 'jpeg', quality: 85 });
await phones[0].screenshot({ path: OUT + '/91_movil_final.png', type: 'jpeg', quality: 85 });
console.log(JSON.stringify({ errores: errors, puntos: await q('select display_name, points from game_private.sketch_players where match_id=$1 order by points desc', [m.id]) }));
await browser.close(); await db.end();
