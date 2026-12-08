import { existsSync, readdirSync } from 'node:fs';
import { join, relative, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import { isSupabasePublicKey } from './src/lib/supabase/publicKey.js';

function partyMediaInventory() {
  const id = 'virtual:party-media';
  const directory = fileURLToPath(new URL('./public/party-media/', import.meta.url));
  return {
    name: 'adria-party-media',
    resolveId(source) {
      return source === id ? '\0' + id : undefined;
    },
    load(source) {
      if (source !== '\0' + id) return;
      const files = existsSync(directory) ? readdirSync(directory, { recursive: true, withFileTypes: true })
        .filter(entry => entry.isFile() && /\.(png|webp|mp4|webm)$/i.test(entry.name))
        .map(entry => relative(directory, join(entry.parentPath, entry.name)).split(sep).join('/'))
        .sort() : [];
      return 'export default ' + JSON.stringify(files);
    },
  };
}

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), 'VITE_SUPABASE_');
  for (const name of ['VITE_SUPABASE_ANON_KEY', 'VITE_SUPABASE_PUBLISHABLE_KEY']) {
    const key = env[name]?.trim();
    if (key && !isSupabasePublicKey(key)) {
      throw new Error(name + ' debe contener una clave pública de Supabase (publishable o anon).');
    }
  }

  return { plugins: [react(), partyMediaInventory()] };
});
