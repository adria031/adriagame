import { useState } from 'react';
import { ChevronLeft, ChevronRight, Flag, Trophy } from 'lucide-react';
import { AVATARS, Avatar } from '../lobby/avatars.jsx';

const PAGE_SIZE = 6;
const formatPoints = new Intl.NumberFormat('es-ES');

function Portrait({ row }) {
  const avatar = AVATARS.find(item => item.id === row.avatar_id) ?? AVATARS[0];
  return <span className="show-portrait" style={{ '--portrait-color': avatar.bg }}><Avatar avatar={avatar} /></span>;
}

function PagedScores({ ranking, podium = false }) {
  const [index, setIndex] = useState(0);
  const pages = Math.max(1, Math.ceil(ranking.length / PAGE_SIZE));
  const page = Math.min(index, pages - 1);
  const visible = ranking.slice(page * PAGE_SIZE, (page + 1) * PAGE_SIZE);
  // Only arrange a single trio around the center spotlight. Shared ranks
  // keep their ordering and paginate without dropping any contestant.
  const ceremonial = podium && ranking.map(row => row.rank).join(',') === '1,2,3';
  const display = ceremonial ? [visible[1], visible[0], visible[2]] : visible;

  return <div className="scoreboard-pages">
    <ol className={podium ? 'show-podium' : 'show-grid'} aria-label={podium ? 'Podio' : 'Clasificación completa'}>
      {display.map(row => <li key={row.player_id} data-rank={row.rank}>
        <span className="show-rank">{row.rank}.º</span>
        <Portrait row={row} />
        <strong className="show-name">{row.display_name}</strong>
        <span className="show-score">{formatPoints.format(row.points)} pts</span>
      </li>)}
    </ol>
    {pages > 1 && <nav className="score-pages" aria-label={podium ? 'Páginas del podio' : 'Páginas de la clasificación'}>
      <button className="button button-secondary" type="button" aria-label="Página anterior" disabled={page === 0} onClick={() => setIndex(page - 1)}><ChevronLeft aria-hidden="true" /></button>
      <span role="status">Página {page + 1} de {pages}</span>
      <button className="button button-secondary" type="button" aria-label="Página siguiente" disabled={page === pages - 1} onClick={() => setIndex(page + 1)}><ChevronRight aria-hidden="true" /></button>
    </nav>}
  </div>;
}

export function Scoreboard({ ranking, final, me }) {
  const [fullStanding, setFullStanding] = useState(false);
  if (me) {
    const own = ranking.find(row => row.player_id === me);
    return <>
      {own && <div className="my-standing">
        <Portrait row={own} />
        <div><h2>Tu posición · {own.rank}.º</h2>
          {ranking.some(row => row.player_id !== me && row.rank === own.rank) && <p>Puesto compartido</p>}
          <strong>{formatPoints.format(own.points)} puntos</strong></div>
      </div>}
      <ol className="mando-ranking" aria-label="Clasificación completa">
        {ranking.map(row => <li key={row.player_id} data-me={row.player_id === me}>
          <b>{row.rank}.º</b><Portrait row={row} /><span>{row.display_name}{row.player_id === me ? ' (tú)' : ''}</span>
          <strong>{formatPoints.format(row.points)} pts</strong>
        </li>)}
      </ol>
    </>;
  }
  if (!final) return <PagedScores ranking={ranking} />;

  return <div className="podium-ceremony">
    {fullStanding
      ? <PagedScores key="clasificacion" ranking={ranking} />
      : <PagedScores key="podio" podium ranking={ranking.filter(row => row.rank <= 3)} />}
    <button className="button button-secondary" type="button" onClick={() => setFullStanding(!fullStanding)}>
      {fullStanding ? <Trophy aria-hidden="true" size={18} /> : <Flag aria-hidden="true" size={18} />}
      {fullStanding ? 'Volver al podio' : 'Clasificación completa'}
    </button>
  </div>;
}
