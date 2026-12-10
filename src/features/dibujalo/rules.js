export const TIMES = Object.freeze({phrase:40,drawing:75,description:35,titles:60,vote:20,preview:4,revealStep:2.5,scores:10});
export const POINTS = Object.freeze({correct:1000,fooled:500,original:300,finalArtist:300,exact:500});
export function chainLength(n) {
  if (!Number.isInteger(n) || n < 3) throw new RangeError('Se necesitan al menos 3 jugadores');
  // La cadena siempre tiene 4 pasos: frase → dibujo → descripción → dibujo.
  return 4;
}
export function assignments(order, length=chainLength(order.length)) {
  const n=order.length;
  if (new Set(order).size!==n || length<4 || length>chainLength(n) || length%2) throw new RangeError('Invalid chain configuration');
  return order.map((_,i)=>Array.from({length},(_,k)=>order[(i+k)%n]));
}
export function titleAssignments(order,length=chainLength(order.length)) {
  const chains=assignments(order,length);
  const offsets=Array.from({length:order.length},(_,i)=>i).filter(i=>i>=2).slice(0,2);
  return chains.flatMap((_,i)=>offsets.map(k=>({chain:i,player:order[(i+k)%order.length]})));
}
export function normalizeText(value) {
  return value.normalize('NFD').replace(/\p{M}/gu,'').toLocaleLowerCase('es').replace(/[^\p{L}\p{N}\s]/gu,'').replace(/\s+/gu,' ').trim();
}
