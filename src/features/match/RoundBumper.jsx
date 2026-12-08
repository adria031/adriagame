import { roundBumperCopy } from './ceremonyRules.js';

export function RoundBumper({ round }) {
  const cue = roundBumperCopy(round);
  if (!cue) return null;
  return <p className="round-bumper" role="status">{cue.headline}</p>;
}
