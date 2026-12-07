import { Sparkles, Flag } from 'lucide-react';

export function roundBumperCopy(round) {
  if (!Number.isInteger(round) || round < 1 || round > 3) return null;
  if (round === 1) return {eyebrow:'RONDA 1 SUPERADA',headline:'El concurso acaba de empezar',next:2};
  if (round === 2) return {eyebrow:'RONDA 2 SUPERADA',headline:'¡Llega la gran final!',next:3};
  return {eyebrow:'TRES RONDAS COMPLETADAS',headline:'¡Vamos a conocer el podio!',next:null};
}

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
