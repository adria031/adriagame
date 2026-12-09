// Capturas reales de la sala y de Adivínalo / Respóndelo jugados en el entorno aislado.
// Usage: node modes.mjs <quiz|respondelo|lobby> <outdir> [--tv=WxH] [--phone=WxH] [--players=N]
import { chromium } from '/home/claude/adriagame_d/node_modules/playwright/index.mjs';
import pg from 'pg';
import fs from 'node:fs';
const MODE = process.argv[2], OUT = process.argv[3];
const arg = (k, d) => (process.argv.find(a => a.startsWith('--' + k + '=')) || '').split('=')[1] || d;
const [TVW, TVH] = arg('tv', '1920x1080').split('x').map(Number);
const [PW, PH] = arg('phone', '390x844').split('x').map(Number);
const N = Number(arg('players', '4'));
fs.mkdirSync(OUT, { recursive: true });
const db = new pg.Pool({ host: '/tmp', port: 54322, user: 'postgres', database: 'adria' });
const sleep = ms => new Promise(r => setTimeout(r, ms));
const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);
const browser = await chromium.launch({ executablePath: '/usr/bin/google-chrome' });
const tv = await (await browser.newContext({ viewport: { width: TVW, height: TVH } })).newPage();
const errors = [];
tv.on('pageerror', e => errors.push('TV ' + e.message));
await tv.goto('http://localhost:5173/');
await tv.waitForSelector('a[aria-label="Abrir el acceso de jugadores"]', { timeout: 30000 });
const code = (await tv.getAttribute('a[aria-label="Abrir el acceso de jugadores"]', 'href')).split('/').pop();
const names = ['Lucía', 'Marcos', 'Carmen', 'Javi', 'Sofía', 'Pablo', 'Irene', 'Dani'];
const phones = [];
for (let i = 0; i < N; i++) {
  const page = await (await browser.newContext({ viewport: { width: PW, height: PH }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 })).newPage();
  page.on('pageerror', e => errors.push(`P${i} ` + e.message));
  await page.goto('http://localhost:5173/play/' + code);
  await page.waitForSelector('#playerName');
  if (i === 0) await page.screenshot({ path: `${OUT}/movil_sala_entrada.png` });
  await page.fill('#playerName', names[i]);
  await page.locator('label[data-occupied="false"] input[name="character"]').first().check({ force: true });
  await page.locator('button[type="submit"]').click();
  phones.push(page);
}
await tv.waitForFunction(n => document.querySelectorAll('[class*="lobbyPlayers"] > div').length >= n, N, { timeout: 40000 });
await sleep(2500);
await tv.screenshot({ path: `${OUT}/tv_sala_${N}j.png` });
await phones[0].screenshot({ path: `${OUT}/movil_sala_espera.png` });
const shot = (p, n) => p.screenshot({ path: `${OUT}/${n}.png` });

if (MODE === 'quiz') {
  await tv.getByRole('button', { name: /Adivínalo/ }).click();
  for (let q = 0; q < 3; q++) {
    // espera a que haya botones de respuesta en los móviles
    await phones[0].waitForSelector('button[aria-label]', { timeout: 60000 });
    await sleep(1200);
    await shot(tv, `tv_adivinalo_pregunta${q + 1}`);
    await shot(phones[0], `movil_adivinalo_pregunta${q + 1}`);
    for (const [i, p] of phones.entries()) {
      const btns = p.locator('button[aria-label]:not([disabled])');
      const c = await btns.count();
      if (c) await btns.nth(i % c).click().catch(() => {});
    }
    await sleep(1500);
    await shot(phones[1], `movil_adivinalo_enviada${q + 1}`);
    await tv.waitForFunction(() => /correct|apagad|acierto|fallo/i.test(document.body.innerHTML), null, { timeout: 40000 }).catch(() => {});
    await sleep(1800);
    await shot(tv, `tv_adivinalo_revelacion${q + 1}`);
    await shot(phones[0], `movil_adivinalo_revelacion${q + 1}`);
    await phones[0].waitForFunction(() => !document.querySelector('button[aria-label]'), null, { timeout: 30000 }).catch(() => {});
  }
}
if (MODE === 'respondelo') {
  await tv.getByRole('button', { name: /Respóndelo/ }).click();
  await phones[0].waitForSelector('textarea', { timeout: 60000 });
  await sleep(1500);
  await shot(tv, 'tv_respondelo_escritura');
  await shot(phones[0], 'movil_respondelo_escritura');
  const answers = ['Un calcetín con ansiedad', 'Mi suegra en patinete', 'Pedirle perdón al wifi', 'Un pulpo en una entrevista de trabajo',
    'Dormir en la bañera', 'Comprar pan con euros del Monopoly', 'Bailar con el perro', 'Llamar a la abuela'];
  for (let round = 0; round < 3; round++) {
    for (const [i, p] of phones.entries()) {
      const areas = p.locator('textarea');
      const n = await areas.count();
      for (let k = 0; k < n; k++) await areas.nth(k).fill(answers[(i + k + round) % answers.length]).catch(() => {});
      await p.getByRole('button', { name: /¡Enviar/ }).click().catch(() => {});
    }
    await sleep(2000);
  }
  // avanza el plazo de escritura en servidor
  await db.query(`update public.duels set phase_deadline=now()-interval '1 second' where game_id in (select id from public.games where room_id=(select id from public.rooms where code=$1)) and status='answering'`, [code]);
  await db.query(`update public.games set phase_deadline=now()-interval '1 second' where room_id=(select id from public.rooms where code=$1)`, [code]);
  await sleep(12000);
  await shot(tv, 'tv_respondelo_duelo');
  await shot(phones[2], 'movil_respondelo_votacion');
  for (const p of phones) {
    const opts = p.locator('form button, button[class*="vote"], button[class*="option"]');
    if (await opts.count()) await opts.first().click().catch(() => {});
  }
  await sleep(9000);
  await shot(tv, 'tv_respondelo_veredicto');
  await shot(phones[0], 'movil_respondelo_veredicto');
}
fs.writeFileSync(`${OUT}/errors_${MODE}.json`, JSON.stringify(errors, null, 1));
log(MODE, 'errors', errors.length, JSON.stringify(errors).slice(0, 300));
await browser.close(); await db.end();
