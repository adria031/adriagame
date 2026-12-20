// Partida real de Mentiroso desde la sala: la tele pulsa «Mentiroso», los móviles escriben y votan por la interfaz.
// Captura tele y móviles en cada fase. Uso: node mentiroso.mjs <carpeta> [jugadores]
import { chromium } from '/home/claude/adriagame_d/node_modules/playwright/index.mjs';
import pg from 'pg';
import fs from 'node:fs';
const OUT = process.argv[2]; const N = Number(process.argv[3] || 4); fs.mkdirSync(OUT, { recursive: true });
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
await tv.screenshot({ path: OUT + '/00_sala.png' });
await tv.getByRole('button', { name: /Mentiroso/ }).click();
const [room] = await q('select id from public.rooms where code=$1', [code]);
const state = async () => (await q('select * from game_private.lie_matches where room_id=$1 order by created_at desc limit 1', [room.id]))[0];
const waitPhase = async (phase, number) => { for (let k = 0; k < 120; k++) { const m = await state(); if (m && m.phase === phase && (!number || m.question_number === number)) return m; await sleep(250); } throw Error('no llegó ' + phase); };
let m = await waitPhase('intro'); await sleep(1800);
await tv.screenshot({ path: OUT + '/01_intro.png' });
await q("update game_private.lie_matches set deadline=now() where id=$1", [m.id]);
const rounds = await q('select number, round, authors, answer from game_private.lie_rounds where match_id=$1 order by number', [m.id]);
const players = await q('select id from public.players where room_id=$1 order by joined_at', [room.id]);
for (const round of [1, 2]) {
  const questions = rounds.filter(r => r.round === round);
  m = await waitPhase('write'); await sleep(2500);
  await tv.screenshot({ path: OUT + `/r${round}_a_escribir_tv.png` });
  for (const [i, p] of phones.entries()) {
    await p.waitForSelector('#match-answer-0', { timeout: 15000 });
    const mine = questions.find(r => r.authors.includes(players[i].id));
    if (i === 0 && round === 1) {
      await p.fill('#match-answer-0', mine.answer); await p.getByRole('button', { name: '¡Colarla!' }).click();
      await p.waitForSelector('[role="status"]'); await sleep(400); await p.screenshot({ path: OUT + '/r1_b_verdad_rechazada.png' });
    }
    await p.fill('#match-answer-0', ['Ochenta y dos', 'Un pingüino', 'En 1912', 'Los vikingos', 'Tres semanas', 'El queso'][(i + round) % 6]);
    if (i === 1) await p.screenshot({ path: OUT + `/r${round}_c_movil_escribe.png` });
    await p.getByRole('button', { name: '¡Colarla!' }).click();
  }
  await sleep(800);
  await phones[0].screenshot({ path: OUT + `/r${round}_d_movil_enviada.png` });
  for (const [k, question] of questions.entries()) {
    const shots = k === 0;
    m = await waitPhase('vote', question.number); await sleep(600);
    if (shots) await tv.screenshot({ path: OUT + `/r${round}_e_leer_tv.png` });
    await sleep(2000);
    const [truth] = await q('select body from game_private.lie_options where match_id=$1 and number=$2 and truth', [m.id, question.number]);
    let voter = 0;
    for (const [i, p] of phones.entries()) {
      if (question.authors.includes(players[i].id)) { if (shots) await p.screenshot({ path: OUT + `/r${round}_f_movil_autor.png` }); continue; }
      const cards = p.locator('button[aria-label^="Opción"]:not([disabled])');
      await cards.first().waitFor({ timeout: 10000 });
      const exact = new RegExp(': ' + truth.body.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '$', 'i');
      const all = await cards.evaluateAll(els => els.map(e => e.getAttribute('aria-label')));
      const label = voter++ % 2 === 0 ? all.find(a => exact.test(a)) : all.find(a => !exact.test(a));
      if (shots && voter === 1) await p.screenshot({ path: OUT + `/r${round}_g_movil_vota.png` });
      await p.locator(`button[aria-label="${label}"]`).click();
    }
    m = await waitPhase('reveal', question.number);
    if (shots) {
      await sleep(1500); await tv.screenshot({ path: OUT + `/r${round}_h_revela_1.png` });
      await sleep(5000); await tv.screenshot({ path: OUT + `/r${round}_i_revela_verdad.png` });
      await phones[1].screenshot({ path: OUT + `/r${round}_j_movil_puntos.png` });
    }
    await q("update game_private.lie_matches set deadline=now() where id=$1", [m.id]);
  }
  if (round === 1) {
    m = await waitPhase('scores'); await sleep(2500); await tv.screenshot({ path: OUT + '/r1_k_marcador.png' });
    await q("update game_private.lie_matches set deadline=now() where id=$1", [m.id]);
  }
}
m = await waitPhase('scores'); await sleep(2500); await tv.screenshot({ path: OUT + '/90_marcador.png' });
await q("update game_private.lie_matches set deadline=now() where id=$1", [m.id]);
m = await waitPhase('finished'); await sleep(4000); await tv.screenshot({ path: OUT + '/91_podio.png' });
await phones[0].screenshot({ path: OUT + '/92_movil_final.png' });
console.log(JSON.stringify({ errores: errors, puntos: await q('select display_name,points from game_private.lie_players where match_id=$1 order by points desc', [m.id]) }));
await browser.close(); await db.end();
