import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import { PartyImage } from '../partyMedia/PartyMedia.jsx';
import { podiumStageRows } from './ceremonyRules.js';

export function CeremonyStage({ ranking }) {
  const positions = podiumStageRows(ranking);
  if (positions.length === 0) return <p role="status">No hay clasificación disponible para el podio.</p>;

  return <section className="tv-podium-stage"
    aria-label="Ceremonia de los ganadores">
    <ol className="tv-podium-pedestals" aria-label="Primeros puestos del concurso">
      {positions.map(row => {
        return <li key={row.player_id} data-rank={row.rank} className="tv-podium-winner">
          <div className="tv-podium-contestant">
            {row.rank === 1 && <PartyImage file="corona_ganadora.png" className="tv-podium-crown" />}
            <span className="tv-podium-portrait">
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
  </section>;
}
