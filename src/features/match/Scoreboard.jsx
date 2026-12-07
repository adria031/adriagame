import { useEffect, useState } from 'react';
import { ArrowDown, ArrowUp, ChevronLeft, ChevronRight, Flag, Trophy } from 'lucide-react';
import { AVATARS } from '../lobby/avatars.jsx';
import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import { CeremonyStage } from './CeremonyStage.jsx';

const PAGE_SIZE = 6;
const formatPoints = new Intl.NumberFormat('es-ES');

function Portrait({ row, pose }) {
  const avatar = AVATARS.find(item => item.id === row.avatar_id) ?? AVATARS[0];
  return <span className="show-portrait" style={{ '--portrait-color': avatar.bg }}><CharacterPortrait profile={row} pose={pose} /></span>;
}

function PagedScores({ ranking, podium = false, compact = false, previousRanks, autoCycle = false }) {
  const [index, setIndex] = useState(0);
  const pageSize = compact ? 4 : PAGE_SIZE;
  const pages = Math.max(1, Math.ceil(ranking.length / pageSize));
  const page = Math.min(index, pages - 1);
  const [manualPage, setManualPage] = useState(false);
  useEffect(() => {
    if (!autoCycle || manualPage || pages < 2) return;
    if (typeof window !== 'undefined' && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    const interval = setInterval(() => setIndex(current => (current + 1) % pages), 6500);
    return () => clearInterval(interval);
  }, [autoCycle, manualPage, pages]);
  const visible = ranking.slice(page * pageSize, (page + 1) * pageSize);
  // Only arrange a single trio around the center spotlight. Shared ranks
  // keep their ordering and paginate without dropping any contestant.
  const ceremonial = podium && ranking.map(row => row.rank).join(',') === '1,2,3';
  const display = ceremonial ? [visible[1], visible[0], visible[2]] : visible;

  return <div className="scoreboard-pages">
    <ol className={podium ? 'show-podium' : 'show-grid'} aria-label={podium ? 'Podio' : 'Clasificación completa'}>
      {display.map((row, position) => {
        const previous = previousRanks?.[row.player_id];
        const delta = Number.isInteger(previous) ? previous - row.rank : 0;
        return <li key={row.player_id} data-rank={row.rank}
          data-rank-movement={delta > 0 ? 'up' : delta < 0 ? 'down' : undefined}
          style={{ '--standing-delay': `${position * 28}ms` }}>
          <span className="show-rank">{row.rank}.º</span>
          <Portrait row={row} pose={podium ? (row.rank === 1 ? 'victory' : 'clap') : 'idle'} />
          <strong className="show-name">{row.display_name}</strong>
          <span className="show-row-points">
            <span className="show-score">{formatPoints.format(row.points)} pts</span>
            {delta !== 0 && <span className="show-rank-delta" aria-label={`Del puesto ${previous} al ${row.rank}`}>
              {delta > 0 ? <ArrowUp aria-hidden="true" /> : <ArrowDown aria-hidden="true" />}
              {Math.abs(delta)}
            </span>}
          </span>
        </li>;
      })}
    </ol>
    {pages > 1 && <nav className="score-pages" aria-label={podium ? 'Páginas del podio' : compact ? 'Páginas del marcador lateral' : 'Páginas de la clasificación'}>
      <button className="button button-secondary" type="button" aria-label="Página anterior" disabled={page === 0} onClick={() => { setManualPage(true); setIndex(page - 1); }}><ChevronLeft aria-hidden="true" /></button>
      <span role="status">Página {page + 1} de {pages}</span>
      <button className="button button-secondary" type="button" aria-label="Página siguiente" disabled={page === pages - 1} onClick={() => { setManualPage(true); setIndex(page + 1); }}><ChevronRight aria-hidden="true" /></button>
    </nav>}
  </div>;
}

export function Scoreboard({ ranking, participants, final, me, compact = false, previousRanks }) {
  const profiles = new Map(participants.map(profile => [profile.player_id, profile]));
  const rows = ranking.map(row => ({ ...profiles.get(row.player_id), ...row }));
  const [fullStanding, setFullStanding] = useState(false);
  if (me) {
    const own = rows.find(row => row.player_id === me);
    return <>
      {own && <div className="my-standing">
        <Portrait row={own} />
        <div><h2>Tu posición · {own.rank}.º</h2>
          {rows.some(row => row.player_id !== me && row.rank === own.rank) && <p>Puesto compartido</p>}
          <strong>{formatPoints.format(own.points)} puntos</strong></div>
      </div>}
      <ol className="mando-ranking" aria-label="Clasificación completa">
        {rows.map(row => <li key={row.player_id} data-me={row.player_id === me}>
          <b>{row.rank}.º</b><Portrait row={row} /><span>{row.display_name}{row.player_id === me ? ' (tú)' : ''}</span>
          <strong>{formatPoints.format(row.points)} pts</strong>
        </li>)}
      </ol>
    </>;
  }
  if (!final) return <PagedScores ranking={rows} compact={compact} previousRanks={previousRanks}
    autoCycle={!compact && !me} />;

  return <div className="podium-ceremony">
    {fullStanding
      ? <PagedScores key="clasificacion" ranking={rows} />
      : <CeremonyStage key="podio" ranking={rows} />}
    <button className="button button-secondary" type="button" onClick={() => setFullStanding(!fullStanding)}>
      {fullStanding ? <Trophy aria-hidden="true" size={18} /> : <Flag aria-hidden="true" size={18} />}
      {fullStanding ? 'Volver al podio' : 'Clasificación completa'}
    </button>
  </div>;
}
