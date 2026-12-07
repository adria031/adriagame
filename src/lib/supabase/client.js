import { isSupabasePublicKey } from './publicKey.js';

let clientPromise;

export async function getSupabaseClient() {
  const url = import.meta.env.VITE_SUPABASE_URL?.trim();
  const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY?.trim()
    || import.meta.env.VITE_SUPABASE_ANON_KEY?.trim();

  if (!url && !key) return null;
  if (!url || !key) {
    throw new Error(
      'Configura VITE_SUPABASE_URL y una clave pública: VITE_SUPABASE_ANON_KEY o VITE_SUPABASE_PUBLISHABLE_KEY.',
    );
  }

  if (!isSupabasePublicKey(key)) {
    throw new Error('La clave de Supabase para el navegador debe ser pública.');
  }

  clientPromise ??= import('@supabase/supabase-js')
    .then(({ createClient }) => createClient(url, key))
    .catch((error) => {
      clientPromise = undefined;
      throw error;
    });

  return clientPromise;
}
