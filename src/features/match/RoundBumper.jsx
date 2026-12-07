import { Sparkles, Flag } from 'lucide-react';
import { roundBumperCopy } from './ceremonyRules.js';

/** Small TV continuity bumper, with no side effects on the server clock. */
export function RoundBumper({ round }) {
  const cue=roundBumperCopy(round);
  if (!cue) return null;
  return <div className="round-bumper" role="status" aria-label="Transición entre rondas">
    <div className="round-bumper-copy">
      <span className="round-bumper-overline"><Sparkles size={20} aria-hidden="true"/> {cue.eyebrow}</span>
      <strong>{cue.headline}</strong>
      <small>{cue.next ? `Próxima: ronda ${cue.next} de 3` : 'Todos los puntos se han registrado'}</small>
    </div>
    <div className="round-bumper-progress" aria-hidden="true">
      {Array.from({length:3},(_,i)=><span key={i} data-completed={i<round}/>)}
      <Flag size={19}/>
    </div>
  </div>;
}
