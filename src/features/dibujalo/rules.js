// Reglas de Dibújalo, solo para mostrar. Los puntos y el reparto los decide PostgreSQL.
// Cada jugador dibuja en secreto una cosa del banco; luego todos menos el dibujante adivinan entre 4 opciones.
export const TIMES = Object.freeze({drawing:80,preview:3,vote:15,reveal:5,scores:10});
export const POINTS = Object.freeze({correctMin:500,correctMax:1000,artistPerHit:300});
export const OPTIONS_PER_DRAWING = 4;
export const CATEGORIES = Object.freeze(['personas','animales','objetos','comida','lugares','acciones']);
export function normalizeText(value) {
  return value.normalize('NFD').replace(/\p{M}/gu,'').toLocaleLowerCase('es').replace(/[^\p{L}\p{N}\s]/gu,'').replace(/\s+/gu,' ').trim();
}
