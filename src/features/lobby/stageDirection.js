/**
 * Stage direction is a pure, read-only projection of the authoritative game.
 * Never changes a score, vote or game phase.
 */
export const CAMERA_CUES = Object.freeze({
  intro: Object.freeze([{camera:'left',ms:0},{camera:'center',ms:900},{camera:'right',ms:1800},{camera:'wide',ms:2700}]),
  question: Object.freeze([{camera:'center',ms:0},{camera:'wide',ms:1400}]),
  writing: Object.freeze([{camera:'wide',ms:0}]),
  voting: Object.freeze([{camera:'left',ms:0},{camera:'right',ms:1150},{camera:'wide',ms:2300}]),
  reveal: Object.freeze([{camera:'center',ms:0},{camera:'wide',ms:1850}]),
  scoreboard: Object.freeze([{camera:'wide',ms:0}]),
  tiebreak: Object.freeze([{camera:'center',ms:0},{camera:'wide',ms:1100}]),
  podium: Object.freeze([{camera:'center',ms:0},{camera:'wide',ms:1900}]),
  postgame: Object.freeze([{camera:'wide',ms:0}]),
});

export function stageCue({phase, podium, postgame, lights = 0} = {}) {
  if(lights>0) return 'intro';
  if(phase === 'finished') {
    if(podium?.required && podium.phase !== 'resolved') return 'tiebreak';
    if(postgame?.available && ['open','runoff'].includes(postgame.status)) return 'postgame';
    return 'podium';
  }
  if(phase === 'question' || phase === 'option_a' || phase === 'option_b') return 'question';
  if(phase === 'answering') return 'writing';
  if(phase === 'voting') return 'voting';
  if(phase === 'reveal') return 'reveal';
  if(phase === 'round_result') return 'scoreboard';
  return 'intro';
}

/** Consistent individual reaction, independent of poll results or random renders. */
export function reactionVariant(playerId) {
  const id = String(playerId ?? '');
  let hash = 0;
  for(let i=0;i<id.length;i++) hash = (Math.imul(hash, 31) + id.charCodeAt(i)) | 0;
  return (hash >>> 0) % 4;
}

/** Public presentation decisions, without relying on private vote data. */
export function characterReactions({cue, playerId, writingStatus, rank, isTied} = {}) {
  const spotlight = Boolean(isTied && cue === 'tiebreak') ||
    (cue === 'writing' && writingStatus === 'pending');
  const podium = ['podium','scoreboard'].includes(cue);
  if(podium && rank === 1) return {pose:'victory',spotlight:true};
  if(podium && rank === 2) return {pose:'clap',spotlight:true};
  if(podium && rank === 3) return {pose:'surprise',spotlight:true};
  if(cue === 'tiebreak' && isTied) return {pose:'surprise',spotlight};
  if(cue === 'reveal')
    return {pose:['laugh','clap','surprise','defeat'][reactionVariant(playerId)],spotlight:false};
  if(cue === 'writing' && writingStatus === 'complete') return {pose:'clap',spotlight:false};
  if(cue === 'voting') return {pose:'idle',spotlight:false};
  return {pose:'idle',spotlight};
}

export function presenterMood(cue, id) {
  if(cue === 'tiebreak') return id === 'bruno' ? 'surprise' : 'thinking';
  if(cue === 'podium' || cue === 'reveal') return id === 'bruno' ? 'celebrate' : 'clap';
  if(cue === 'question') return id === 'bruno' ? 'speaking' : 'listening';
  if(cue === 'voting') return id === 'bruno' ? 'listening' : 'speaking';
  return 'idle';
}
