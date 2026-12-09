// Auditoría de recursos en el navegador: detecta imágenes rotas, errores HTTP y peticiones fallidas.
// No basta con que no haya errores de JavaScript: una <img> o una <image> de SVG puede fallar en silencio.
//
// watch(page, label, problems): registra respuestas HTTP >= 400 y peticiones fallidas de la página.
// audit(page, screen, problems): en la pantalla actual, comprueba cada <img> (cargada y con tamaño real)
//   y cada <image> de SVG (la descarga y verifica que es una imagen que el navegador puede decodificar).
//
// Las locuciones del presentador son opcionales hasta que existan los mp3: el juego las consulta con HEAD
// y, si faltan, sigue sin ellas. Esa consulta se registra aparte como «locución pendiente», no como error.

export const OPTIONAL_VOICE = /\/media\/voice\/fiesta\/[a-z0-9_]+\.mp3$/;

export function watch(page, label, problems, pendingVoices = new Set()) {
  page.on('response', response => {
    const url = response.url();
    if (response.status() < 400) return;
    if (OPTIONAL_VOICE.test(new URL(url).pathname)) { pendingVoices.add(new URL(url).pathname.split('/').pop()); return; }
    problems.push({ page: label, kind: 'http', status: response.status(), url });
  });
  page.on('requestfailed', request => {
    const url = request.url();
    const reason = request.failure()?.errorText ?? '';
    // Las cancelaciones al cambiar de pantalla o de vídeo no son fallos de recurso.
    if (/ERR_ABORTED|NS_BINDING_ABORTED/.test(reason)) return;
    problems.push({ page: label, kind: 'requestfailed', reason, url });
  });
}

export async function audit(page, screen, problems) {
  const found = await page.evaluate(async () => {
    const issues = [];
    const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
    // Da tiempo a que terminen las imágenes que se están cargando.
    for (let i = 0; i < 30 && [...document.images].some(img => !img.complete); i += 1) await wait(100);
    for (const img of document.images) {
      if (!img.getAttribute('src')) continue;
      if (!img.complete) issues.push({ kind: 'img-incompleta', url: img.currentSrc || img.src });
      else if (img.naturalWidth === 0 || img.naturalHeight === 0) issues.push({ kind: 'img-rota', url: img.currentSrc || img.src });
    }
    const svgImages = [...document.querySelectorAll('svg image')]
      .map(node => node.getAttribute('href') || node.getAttribute('xlink:href')).filter(Boolean);
    for (const href of [...new Set(svgImages)]) {
      const url = new URL(href, location.href).href;
      try {
        const response = await fetch(url, { cache: 'force-cache' });
        const type = response.headers.get('content-type') ?? '';
        if (!response.ok || !type.startsWith('image/')) { issues.push({ kind: 'svg-image', url, status: response.status, type }); continue; }
        await createImageBitmap(await response.blob());
      } catch (error) {
        issues.push({ kind: 'svg-image-decodificacion', url, error: String(error) });
      }
    }
    return { issues, images: document.images.length, svgImages: svgImages.length };
  });
  for (const issue of found.issues) problems.push({ screen, ...issue });
  return found;
}
