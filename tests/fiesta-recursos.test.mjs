import assert from 'node:assert/strict';
import { existsSync, readFileSync, statSync } from 'node:fs';
import test from 'node:test';

// Integridad de los recursos gráficos de La Gran Fiesta: cada nombre que usa el código existe en
// public/media, es una imagen válida con tamaño real y, si hay compilación, está copiado en dist.
// Ojo: un archivo que falte no da error HTTP (la aplicación devuelve la página con 200), así que esta
// comprobación y la auditoría del navegador (scripts/entorno-aislado/auditoria-imagenes.mjs) son las
// que detectan imágenes rotas.

const root = new URL('../', import.meta.url);
const read = path => readFileSync(new URL(path, root), 'utf8');
const sources = ['src/ui/fiesta/FiestaTv.jsx', 'src/ui/fiesta/FiestaMobile.jsx', 'src/ui/fiesta/BallBoard.jsx'].map(read).join('\n');

function pngSize(path) {
  const data = readFileSync(path);
  assert.deepEqual([...data.subarray(0, 8)], [137, 80, 78, 71, 13, 10, 26, 10], path + ' no es un PNG');
  assert.equal(data.subarray(12, 16).toString('latin1'), 'IHDR', path);
  return { width: data.readUInt32BE(16), height: data.readUInt32BE(20), bytes: data.length };
}

// Nombres fijos del código y nombres compuestos (icono_<modo>, premio_<premio>, rotulo_<sorpresa>, categoria_<…>).
function referencedImages() {
  const names = new Set();
  for (const [, name] of sources.matchAll(/fiestaAsset\('([a-z_]+)'\)/g)) names.add(name);
  for (const [, name] of sources.matchAll(/icon: '([a-z_]+)'/g)) names.add(name);
  for (const [, name] of sources.matchAll(/'(estrella(?:_pequena)?)'/g)) names.add(name);
  const awards = [...read('src/ui/fiesta/FiestaTv.jsx').match(/export const AWARDS = \{([\s\S]*?)\n\};/)[1].matchAll(/^\s+([a-z]+): \{/gm)].map(m => m[1]);
  assert.deepEqual(awards, ['picasso', 'engano', 'cerebrito', 'payaso', 'remontada', 'alma']);
  for (const award of awards) names.add('premio_' + award);
  for (const mode of ['respondelo', 'adivinalo', 'mentiroso', 'dibujalo']) names.add('icono_' + mode);
  for (const surprise of ['doble', 'rebote']) names.add('rotulo_' + surprise);
  assert(sources.includes("fiestaAsset('icono_' + mode)") && sources.includes("fiestaAsset('premio_' + award.award)")
    && sources.includes("fiestaAsset('rotulo_' + surprise)"), 'los nombres compuestos siguen el patrón comprobado');
  return [...names].sort();
}

test('cada imagen de Fiesta que usa el código existe y es un PNG válido con tamaño real', () => {
  const names = referencedImages();
  assert.equal(names.length, 21);
  for (const name of names) {
    const path = new URL('public/media/fiesta/' + name + '.png', root);
    assert(existsSync(path), 'falta public/media/fiesta/' + name + '.png');
    const { width, height, bytes } = pngSize(path);
    assert(width >= 96 && height >= 96 && bytes > 1000, name + ' tiene un tamaño sospechoso');
  }
});

test('los tamaños se corresponden con su uso en pantalla', () => {
  const size = name => pngSize(new URL('public/media/fiesta/' + name + '.png', root));
  assert.deepEqual(size('estrella'), { ...size('estrella'), width: 256, height: 256 });
  assert.deepEqual([size('estrella_pequena').width, size('estrella_pequena').height], [96, 96]);
  assert(size('logo_gran_fiesta').width >= 1200);
  for (const name of ['icono_respondelo', 'categoria_dibujo', 'premio_alma']) assert.equal(size(name).width, 320);
});

test('fondo, póster y transición de Fiesta existen y no están vacíos', () => {
  const media = read('src/ui/adapters/media.js');
  assert.match(media, /fiesta: 'fondo_fiesta_loop'/);
  assert.match(media, /fiesta: 'transicion_fiesta'/);
  for (const path of ['public/media/bg/fondo_fiesta_loop.mp4', 'public/media/bg/posters/fondo_fiesta_loop.jpg',
    'public/media/transitions/transicion_fiesta.webm']) {
    assert(existsSync(new URL(path, root)), 'falta ' + path);
    assert(statSync(new URL(path, root)).size > 10000, path + ' está vacío');
  }
  const webm = readFileSync(new URL('public/media/transitions/transicion_fiesta.webm', root));
  assert.deepEqual([...webm.subarray(0, 4)], [0x1a, 0x45, 0xdf, 0xa3], 'la transición no es WebM');
  const jpg = readFileSync(new URL('public/media/bg/posters/fondo_fiesta_loop.jpg', root));
  assert.deepEqual([...jpg.subarray(0, 2)], [0xff, 0xd8], 'el póster no es JPEG');
});

test('la compilación incluye los mismos recursos, byte a byte', { skip: !existsSync(new URL('dist/index.html', root)) && 'sin compilación' }, () => {
  for (const name of referencedImages()) {
    const source = readFileSync(new URL('public/media/fiesta/' + name + '.png', root));
    const built = new URL('dist/media/fiesta/' + name + '.png', root);
    assert(existsSync(built), 'la compilación no incluye ' + name + '.png');
    assert(source.equals(readFileSync(built)), name + '.png difiere en la compilación');
  }
});
