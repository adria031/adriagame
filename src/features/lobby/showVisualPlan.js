/**
 * Pure visual direction. The stage renderer never authorizes or changes results.
 * Keep animations short and legible, with a static reduced-motion fallback.
 */
export const VISUAL_CUES = Object.freeze({
  intro: Object.freeze({ flash:false, beams:true, confetti:0, rim:'warm' }),
  question: Object.freeze({ flash:false, beams:true, confetti:0, rim:'violet' }),
  writing: Object.freeze({ flash:false, beams:false, confetti:0, rim:'warm' }),
  voting: Object.freeze({ flash:false, beams:true, confetti:0, rim:'violet' }),
  reveal: Object.freeze({ flash:true, beams:true, confetti:8, rim:'gold' }),
  scoreboard: Object.freeze({ flash:false, beams:true, confetti:0, rim:'gold' }),
  tiebreak: Object.freeze({ flash:false, beams:true, confetti:0, rim:'amber' }),
  podium: Object.freeze({ flash:true, beams:true, confetti:24, rim:'gold' }),
  postgame: Object.freeze({ flash:false, beams:true, confetti:0, rim:'violet' }),
});
export function visualCue(scene) {
  return Object.hasOwn(VISUAL_CUES, scene) ? VISUAL_CUES[scene] : VISUAL_CUES.intro;
}
export function sparklePosition(index) {
  if (!Number.isInteger(index) || index < 0) return null;
  return { left: `${4 + (index * 37) % 92}%`,
    delay: `${(index % 9) * 70}ms`, duration: `${1700 + (index % 5) * 170}ms` };
}
