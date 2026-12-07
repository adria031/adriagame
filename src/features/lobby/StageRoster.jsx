import { useState } from 'react';
import { ChevronLeft, ChevronRight, MicVocal } from 'lucide-react';
import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';

// Only the stage presentation is paged. Every participant stays in the room.
const AVATARS_PER_PAGE = 8;
const CONFETTI_PIECES = 16;

const writingLabels = {
  pending: 'Pendiente',
  complete: 'Confirmada',
  neutral: 'En espera',
};

export function StageRoster({ players, arrivals, activity }) {
  const [selectedPage, setSelectedPage] = useState(0);
  const pages = Math.max(1, Math.ceil(players.length / AVATARS_PER_PAGE));
  const page = Math.min(selectedPage, pages - 1);
  const visible = players.slice(page * AVATARS_PER_PAGE, (page + 1) * AVATARS_PER_PAGE);
  const joined = new Set(arrivals);
  const visibleArrivals = visible.filter(({ id }) => joined.has(id));

  return (
    <div className={pages > 1 ? 'contestants roster-paged' : 'contestants'} data-writing={activity ? true : undefined}>
      {players.length === 0 && <div className="empty-stage"><MicVocal size={34} aria-hidden="true" /><p>El escenario te espera</p></div>}
      <ul className="contestant-grid" aria-label="Participantes de la sala">
        {visible.map((player, index) => (
          <li className={joined.has(player.id) ? 'contestant arriving' : 'contestant'} key={player.id}
            style={{ '--seat': index }} data-writing-status={activity?.[player.id]} data-disconnected={player.status === 'disconnected' || undefined}>
            <div className="contestant-avatar">
              {activity && <i className="contestant-beam" aria-hidden="true" />}
              <CharacterPortrait profile={player} pose={joined.has(player.id) ? 'greet' : 'idle'} />
            </div>
            <span>{player.display_name}{player.status === 'disconnected' && <span className="connection-label"> · Sin conexión</span>}</span>
            {activity?.[player.id] && <span className="contestant-writing-label">
              {writingLabels[activity[player.id]]}
            </span>}
          </li>
        ))}
      </ul>
      {pages > 1 && <nav className="roster-navigation" aria-label="Páginas de avatares">
        <button type="button" aria-label="Página anterior de avatares" disabled={page === 0} onClick={() => setSelectedPage(page - 1)}>
          <ChevronLeft size={18} aria-hidden="true" />
        </button>
        <span aria-live="polite">Página {page + 1} de {pages}</span>
        <button type="button" aria-label="Página siguiente de avatares" disabled={page === pages - 1} onClick={() => setSelectedPage(page + 1)}>
          <ChevronRight size={18} aria-hidden="true" />
        </button>
      </nav>}
      {visibleArrivals.length > 0 && <div className="confetti" key={visibleArrivals.map(({ id }) => id).join(',')} aria-hidden="true">
        {Array.from({ length: CONFETTI_PIECES }, (_, index) => <i key={index} style={{ '--i': index, '--x': `${((index * 47) % 310) - 155}px`, '--y': `${55 + (index * 19) % 130}px`, '--spin': `${index * 73}deg` }} />)}
      </div>}
    </div>
  );
}
