export const isSessionCode = (code) => /^[A-F0-9]{6}$/.test(code ?? '');

export function playerUrl(code) {
  return new URL('/play/' + code, window.location.origin).href;
}
