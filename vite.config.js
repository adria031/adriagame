import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import { isSupabasePublicKey } from './src/lib/supabase/publicKey.js';

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), 'VITE_SUPABASE_');
  for (const name of ['VITE_SUPABASE_ANON_KEY', 'VITE_SUPABASE_PUBLISHABLE_KEY']) {
    const key = env[name]?.trim();
    if (key && !isSupabasePublicKey(key)) {
      throw new Error(name + ' debe contener una clave pública de Supabase (publishable o anon).');
    }
  }

  return { plugins: [react()] };
});
