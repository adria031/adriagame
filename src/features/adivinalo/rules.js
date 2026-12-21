// Presentation constants only. Authoritative scoring belongs to PostgreSQL.
export const ROUND_RULES = Object.freeze([
  { name: 'Calentamiento', rule: 'Acierta rápido: entre 500 y 1000 puntos.', min: 500, max: 1000 },
  { name: 'Dedo rápido', rule: 'Los primeros en acertar ganan más: 1000, 600, 300 y 150 el resto.', awards: [1000, 600, 300, 150] },
  { name: 'Cuenta atrás final', rule: '¡El valor de la pregunta baja cada segundo!', min: 200, max: 2000 }
]);
export const QUESTION_TYPES = Object.freeze(['choice4', 'truefalse', 'number', 'order']);
export const QUESTIONS_PER_ROUND = 6;
export const TOTAL_QUESTIONS = 18;
export const PHASE_SECONDS = Object.freeze({ round_intro: 10, question: 3, reveal: 5, round_result: 10 });
export function answerSeconds(type) {
  if (!QUESTION_TYPES.includes(type)) throw new Error('INVALID_QUESTION_TYPE');
  return type === 'number' || type === 'order' ? 20 : 15;
}
export const STREAK_THRESHOLD = 3;
export const STREAK_BONUS = 100;
export const EXACT_NUMBER_BONUS = 200;
