// Genera src/features/fiesta/voiceText.js (subtítulos del presentador) a partir de docs/fiesta-locuciones.md.
// Uso: node scripts/locuciones_texto.mjs
import { readFileSync, writeFileSync } from 'node:fs';
const doc = readFileSync(new URL('../docs/fiesta-locuciones.md', import.meta.url), 'utf8');
const rows = [...doc.matchAll(/^\| ([a-z0-9_]+) \| (.*?) \|$/gm)].map(([, name, text]) => [name, text.replace(/\s*\(va mezclada.*?\)$/, '')]);
const body = rows.map(([name, text]) => `  ${name}: ${JSON.stringify(text)},`).join('\n');
writeFileSync(new URL('../src/features/fiesta/voiceText.js', import.meta.url),
  `// Generado con scripts/locuciones_texto.mjs desde docs/fiesta-locuciones.md: no editar a mano.\n// Texto de cada locución, para los subtítulos del presentador en la tele.\nexport const VOICE_TEXT = Object.freeze({\n${body}\n});\n`);
console.log(rows.length, 'locuciones');
