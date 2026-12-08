import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { chromium } from 'playwright';
import { createServer } from 'vite';
import { PNG } from 'pngjs';

const directory = process.env.SCREENS_DIR ?? 'docs/screens';
await mkdir(directory, { recursive: true });
const server = await createServer({ server: { host: '127.0.0.1', port: 4192, strictPort: true }, logLevel: 'error' });
await server.listen();
let browser;
try {
  browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH, args: ['--no-sandbox'] });
  const targets = [
    ['tv', 1920, 1080], ['tv', 1366, 768], ['tv', 3840, 2160],
    ['mobile', 390, 844], ['mobile', 360, 740], ['mobile', 430, 932],
  ];
  for (const [screen, width, height] of targets) {
    const page = await browser.newPage({ viewport: { width, height }, reducedMotion: 'reduce' });
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.goto('http://127.0.0.1:4192/scripts/screens.html?debug=cards');
    await page.waitForFunction(() => window.fixture);
    const phases = screen === 'tv'
      ? ['lobby', 'intro', 'answering', 'question', 'option_a', 'option_b', 'voting', 'reveal', 'round_result', 'finished', 'tie', 'postgame']
      : ['join', 'wait', 'answering', 'question', 'option_a', 'option_b', 'voting', 'reveal', 'round_result', 'finished', 'tie'];
    let initialCard;
    let initialPixels;
    const cases = [
      ...phases.map(phase => ({ phase, sample: 'larga', count: 8 })),
      { phase: screen === 'tv' ? 'lobby' : 'wait', sample: 'larga', count: 3 },
      { phase: 'voting', sample: 'palabra', count: 3 },
      { phase: 'voting', sample: 'continua', count: 8 },
      { phase: 'voting', sample: 'remates', count: 8 },
    ];
    for (const { phase, sample, count } of cases) {
      await page.evaluate(props => window.fixture(props), { screen, phase, sample, count });
      await page.evaluate(async () => {
        await document.fonts.ready;
        await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
        await Promise.all([...document.images].map(image => image.decode()));
      });
      const overflow = await page.locator('[data-autofit]:visible').evaluateAll(nodes =>
        nodes.filter(node => node.firstElementChild.scrollHeight > node.clientHeight + 2 ||
          node.firstElementChild.scrollWidth > node.clientWidth + 2).filter(node => getComputedStyle(node).overflowY !== 'auto').map(node => ({ text: node.textContent, width: node.clientWidth, height: node.clientHeight,
          heightText: node.firstElementChild.scrollHeight, widthText: node.firstElementChild.scrollWidth,
          font: node.firstElementChild.style.fontSize })));
      assert.deepEqual(overflow, [], `Desbordamiento en ${screen} ${width} ${phase} ${sample}`);
      assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
      assert.deepEqual(errors, []);
      const day = `${phase}_${width}x${height}_${sample}-${count}j`;
      await page.screenshot({ path: `${directory}/${day}.png`, animations: 'disabled' });
      if (sample === 'larga' && count === 8 && ['option_b', 'voting', 'reveal'].includes(phase) && screen === 'tv') {
        const card = page.locator('[data-card=A]');
        const bounds = await card.boundingBox();
        if (phase === 'option_b') {
          initialCard = bounds;
          initialPixels = PNG.sync.read(await card.locator('[data-safe-area]').screenshot({ animations: 'disabled' }));
        } else {
          assert.deepEqual(bounds, initialCard);
          if (phase === 'voting' || phase === 'reveal') {
            const pixels = PNG.sync.read(await card.locator('[data-safe-area]').screenshot({ animations: 'disabled' }));
            assert(initialPixels.data.equals(pixels.data), 'Los píxeles del texto ganador cambiaron entre fases');
          }
        }
      }
    }
    await page.close();
    console.log(`${screen} ${width}×${height} · ${cases.length} capturas`);
  }
  const motion = await browser.newPage({ viewport: { width: 960, height: 540 } });
  await motion.goto('http://127.0.0.1:4192/scripts/screens.html');
  await motion.waitForFunction(() => window.fixture);
  await motion.evaluate(() => window.fixture({ screen: 'tv', phase: 'answering', motion: true }));
  await motion.waitForFunction(() => [...document.querySelectorAll('video[loop]')].some(video => video.readyState >= 3 && video.dataset.on === 'true'));
  await motion.evaluate(() => window.fixture({ screen: 'tv', phase: 'question', motion: true }));
  const wipe = motion.locator('video:not([loop])');
  await wipe.waitFor();
  await motion.waitForFunction(() => document.querySelector('video:not([loop])')?.currentTime > .1);
  for (let frame = 0; frame < 9; frame++) {
    const png = PNG.sync.read(await motion.screenshot());
    let visible = 0;
    for (let i = 0; i < png.data.length; i += 4 * 31) {
      if (Math.max(png.data[i], png.data[i + 1], png.data[i + 2]) > 25) visible++;
    }
    assert(visible > png.width * png.height / 62, 'Fotograma de transición oscuro');
    await motion.waitForTimeout(100);
  }
  await wipe.waitFor({ state: 'detached' });
  await motion.waitForFunction(() => [...document.querySelectorAll('video[loop]')].some(video =>
    video.dataset.on === 'true' && video.src.includes('fondo_cuadros_loop')));
  await motion.screenshot({ path: directory + '/transicion_960x540_con-movimiento.png' });
  await motion.close();
  console.log('Transición WebM y cruce de vídeo verificados con movimiento');
} finally {
  await browser?.close();
  await server.close();
}
