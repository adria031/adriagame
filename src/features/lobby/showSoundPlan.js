/**
 * Original TV sound effects, represented as small synthesizer recipes.
 * No external music/samples; frequencies are in Hz and durations in seconds.
 * Each sound is short and deliberately quieter than the main music track.
 */
export const SHOW_SOUNDS = Object.freeze({
  drawTick: Object.freeze([{hz:715,at:0,for:.07}]),
  drawReceived: Object.freeze([{hz:650,at:0,for:.075}]),
  drawPencil: Object.freeze([{hz:185,at:0,for:.10},{hz:220,at:.11,for:.13}]),
  drawExact: Object.freeze([{hz:494,at:0,for:.09},{hz:784,at:.12,for:.15}]),
  drawPhase: Object.freeze([{hz:440,at:0,for:.08},{hz:554,at:.09,for:.08},{hz:659,at:.18,for:.12}]),
  drawSeal: Object.freeze([{hz:165,at:0,for:.12},{hz:220,at:.04,for:.1}]),
  drawCarousel: Object.freeze([{hz:523,at:0,for:.06},{hz:659,at:.06,for:.06}]),
  fiestaPeg: Object.freeze([{hz:880,at:0,for:.05}]),
  fiestaLand: Object.freeze([{hz:262,at:0,for:.1},{hz:392,at:.09,for:.1},{hz:523,at:.18,for:.2}]),
  fiestaStar: Object.freeze([{hz:1175,at:0,for:.06},{hz:1568,at:.06,for:.09}]),
  fiestaSurprise: Object.freeze([{hz:311,at:0,for:.08},{hz:466,at:.09,for:.08},{hz:622,at:.18,for:.08},{hz:932,at:.27,for:.18}]),
  fiestaDrumroll: Object.freeze([{hz:196,at:0,for:.05},{hz:196,at:.08,for:.05},{hz:196,at:.16,for:.05},{hz:196,at:.24,for:.05},{hz:262,at:.32,for:.05},{hz:330,at:.4,for:.1}]),
  fiestaFanfare: Object.freeze([{hz:392,at:0,for:.12},{hz:523,at:.14,for:.12},{hz:659,at:.28,for:.12},{hz:784,at:.42,for:.14},{hz:1047,at:.6,for:.35}]),
  intro: Object.freeze([{hz:330,at:0,for:.09},{hz:440,at:.11,for:.09},{hz:587,at:.22,for:.19}]),
  question: Object.freeze([{hz:392,at:0,for:.11},{hz:523,at:.13,for:.16}]),
  writing: Object.freeze([{hz:440,at:0,for:.075}]),
  voting: Object.freeze([{hz:330,at:0,for:.11},{hz:294,at:.14,for:.13}]),
  reveal: Object.freeze([{hz:392,at:0,for:.1},{hz:494,at:.11,for:.1},{hz:659,at:.24,for:.23}]),
  scoreboard: Object.freeze([{hz:392,at:0,for:.11},{hz:523,at:.12,for:.12},{hz:587,at:.26,for:.17}]),
  tiebreak: Object.freeze([{hz:415,at:0,for:.1},{hz:311,at:.13,for:.1},{hz:415,at:.26,for:.2}]),
  podium: Object.freeze([{hz:523,at:0,for:.12},{hz:659,at:.15,for:.14},{hz:784,at:.31,for:.15},{hz:1047,at:.49,for:.3}]),
  postgame: Object.freeze([{hz:349,at:0,for:.11},{hz:440,at:.12,for:.2}]),
});

export function soundForStage(scene) {
  return Object.hasOwn(SHOW_SOUNDS,scene) ? SHOW_SOUNDS[scene] : null;
}

/**
 * A cue is generated from public server scene state, not React renders.
 * Normal data refreshes never replay a cue. A distinct duel or answer turn
 * may have the same TV scene and should still receive its own cue.
 */
export function soundCueKey({gameId, scene, roundNumber, moment = ''} = {}) {
  if(typeof gameId !== 'string' || !gameId || !soundForStage(scene)) return null;
  const round = Number.isInteger(roundNumber) && roundNumber > 0 ? roundNumber : 0;
  return `${gameId}:${round}:${scene}:${String(moment)}`;
}
