export const MIN_PLAYERS = 8;
export const MAX_PLAYERS = 16;
export const DEMO_COUNTS = [0, 7, 8, 16];
const STORAGE_KEY = 'adria-game:demo-tv';
const SESSION_PATTERN = /^[A-Z0-9]{6}$/;

export const isSessionCode = (code) => SESSION_PATTERN.test(code ?? '');

export function getDemoSession() {
  let session;
  try {
    session = JSON.parse(localStorage.getItem(STORAGE_KEY));
  } catch {
    // The demo can still open when storage is disabled.
  }
  if (isSessionCode(session?.code) && DEMO_COUNTS.includes(session.count)) return session;
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const code = Array.from(crypto.getRandomValues(new Uint8Array(6)), (byte) => alphabet[byte % alphabet.length]).join('');
  return { code, count: 7 };
}

export function saveDemoSession(session) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(session));
  } catch {
    // Keep using the in-memory session if storage is unavailable.
  }
}

export function playerUrl(code) {
  return new URL('/play/' + code, window.location.origin).href;
}
