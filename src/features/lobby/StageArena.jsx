import { useEffect, useMemo, useState } from 'react';
import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import { Mic2 } from 'lucide-react';
import { arenaSeats } from './arenaSeats.js';
import { ArenaWebGL } from './ArenaWebGL.jsx';
import './arena.css';

const CAMERA_STOPS = ['left','center','right','wide'];
const statusLabel = { pending:'Pensando', complete:'Enviado', neutral:'Esperando' };

export function StageArena({ players, activity, intro = false, motion = true, ranking = null }) {
  const seats = useMemo(() => arenaSeats(players), [players]);
  const profiles = useMemo(() => seats.map(({player}) => player), [seats]);
  const positions = useMemo(() => new Map((ranking ?? []).map(item => [item.player_id, item.rank])),[ranking]);
  const sceneKey = useMemo(() => seats.map(({player}) => {
    const id=player.id ?? player.player_id;
    return `${id}:${activity?.[id] ?? 'neutral'}:${positions.get(id) ?? 0}`;
  }).join('|'), [seats, activity, positions]);
  const [camera, setCamera] = useState('wide');
  const [webglReady, setWebglReady] = useState(false);

  useEffect(() => {
    if (!intro || !motion || typeof window === 'undefined' ||
        window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      setCamera('wide');
      return;
    }
    // A quick televised sweep. All contestants remain in the DOM throughout.
    const timings = [0,950,1900,2850];
    const timeouts = CAMERA_STOPS.map((stop,index) =>
      window.setTimeout(() => setCamera(stop),timings[index]));
    return () => timeouts.forEach(window.clearTimeout);
  }, [intro, motion]);

  return <section className="arena" data-camera={camera} data-webgl={webglReady ? 'true' : undefined}
    data-writing={activity ? true : undefined}
    aria-label={`Gradas del plató con ${seats.length} participantes`}>
    <div className="arena-lights" aria-hidden="true"><i /><i /><i /></div>
    <ArenaWebGL players={profiles} motion={motion} sceneKey={sceneKey} onReady={setWebglReady} />
    <div className="arena-camera">
      <div className="arena-tiers">
        {[0,1,2].map(tier => <ol className="arena-tier" key={tier}
          data-tier={tier} aria-label={`Grada ${tier+1}`}>
          {seats.filter(seat => seat.tier === tier).map(({player, slot, arcOffset, angle}) => {
            const id = player.id ?? player.player_id;
            const state = activity?.[id] ?? 'neutral';
            const disconnected = player.status === 'disconnected';
            const rank = positions.get(id);
            const medal = Number.isInteger(rank) && rank >= 1 && rank <= 3 ? rank : null;
            return <li className="arena-player" key={id}
              data-writing-status={activity ? state : undefined}
              data-medal={medal ?? undefined}
              data-disconnected={disconnected || undefined}
              style={{
                '--arc-lift': `${arcOffset}%`,
                '--arc-turn': `${angle}deg`,
                '--seat-index':slot,
              }}>
              <span className="arena-spotlight" aria-hidden="true" />
              <div className="arena-character">
                <CharacterPortrait profile={player} pose={medal === 1 ? 'victory' : medal ? 'clap' : state==='complete' ? 'clap' : 'idle'} />
              </div>
              <strong className="arena-name">{medal ? `${medal}.º · ` : ''}{player.display_name ?? 'Participante'}</strong>
              {activity && state !== 'neutral' && <span className="arena-status">
                {statusLabel[state]}
              </span>}
              {disconnected && <span className="arena-offline">Sin conexión</span>}
            </li>;
          })}
        </ol>)}
      </div>
    </div>
    <div className="arena-presenter arena-presenter--left" data-presenter="bruno">
      <Mic2 size={18} aria-hidden="true" /><strong>Bruno</strong>
    </div>
    <div className="arena-presenter arena-presenter--right" data-presenter="vera">
      <Mic2 size={18} aria-hidden="true" /><strong>Vera</strong>
    </div>
    {seats.length === 0 && <p className="arena-empty">El plató espera a sus concursantes</p>}
  </section>;
}
