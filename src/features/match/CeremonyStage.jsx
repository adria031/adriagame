import { useEffect, useState } from 'react';
import { Crown, Sparkles } from 'lucide-react';
import { AVATARS } from '../lobby/avatars.jsx';
import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import { podiumStageRows } from './ceremonyRules.js';

/** The server's ranks and scores are displayed unchanged. This is purely a TV scene. */
export function CeremonyStage({ ranking }) {
  const positions = podiumStageRows(ranking);
  const [motionOff, setMotionOff] = useState(false);

  useEffect(() => {
    const query = window.matchMedia('(prefers-reduced-motion: reduce)');
    const update = () => setMotionOff(query.matches);
    update();
    query.addEventListener?.('change', update);
    return () => query.removeEventListener?.('change', update);
  }, []);

  if (positions.length === 0) return <p role="status">No hay clasificación disponible para el podio.</p>;

  return <section className="tv-podium-stage" data-motion-off={motionOff || undefined}
    aria-label="Ceremonia de los ganadores">
    <div className="tv-podium-marquee" aria-hidden="true">
      <Sparkles /><span>EL GRAN PODIO</span><Sparkles />
    </div>
    <div className="tv-podium-spotlights" aria-hidden="true"><i /><i /><i /></div>
    <ol className="tv-podium-pedestals" aria-label="Primeros puestos del concurso">
      {positions.map(row => {
        const avatar = AVATARS.find(entry => entry.id === row.avatar_id) ?? AVATARS[0];
        return <li key={row.player_id} data-rank={row.rank} className="tv-podium-winner">
          <div className="tv-podium-contestant">
            {row.rank === 1 && <Crown size={30} aria-label="Primer puesto" className="tv-podium-crown"/>}
            <span className="tv-podium-portrait" style={{'--portrait-color':avatar.bg}}>
              <CharacterPortrait profile={row} pose={row.rank===1?'victory':'clap'}/>
            </span>
            <strong className="tv-podium-name">{row.display_name}</strong>
            <span className="tv-podium-points">{new Intl.NumberFormat('es-ES').format(row.points)} pts</span>
          </div>
          <div className="tv-podium-block" aria-hidden="true">
            <span>{row.rank}</span>
          </div>
        </li>;
      })}
    </ol>
    <div className="tv-podium-sparkles" aria-hidden="true">
      {Array.from({length:18},(_,i)=><i key={i} style={{'--spark-index':i}} />)}
    </div>
  </section>;
}
