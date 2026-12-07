import { useEffect, useMemo, useState } from 'react';
import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import { arenaSeats } from './arenaSeats.js';
import './arena.css';

const CAMERA_STOPS = ['left','center','right','wide'];
const statusLabel = { pending:'Pensando', complete:'Enviado', neutral:'Esperando' };

export function StageArena({ players, activity, intro = false, motion = true }) {
  const seats = useMemo(() => arenaSeats(players), [players]);
  const [camera, setCamera] = useState('wide');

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

  return <section className="arena" data-camera={camera}
    data-writing={activity ? true : undefined}
    aria-label={`Gradas del plató con ${seats.length} participantes`}>
    <div className="arena-lights" aria-hidden="true"><i /><i /><i /></div>
    <div className="arena-camera">
      <div className="arena-tiers">
        {[0,1,2].map(tier => <ol className="arena-tier" key={tier}
          data-tier={tier} aria-label={`Grada ${tier+1}`}>
          {seats.filter(seat => seat.tier === tier).map(({player, slot, arcOffset, angle}) => {
            const id = player.id ?? player.player_id;
            const state = activity?.[id] ?? 'neutral';
            const disconnected = player.status === 'disconnected';
            return <li className="arena-player" key={id}
              data-writing-status={activity ? state : undefined}
              data-disconnected={disconnected || undefined}
              style={{
                '--arc-lift': `${arcOffset}%`,
                '--arc-turn': `${angle}deg`,
                '--seat-index':slot,
              }}>
              <span className="arena-spotlight" aria-hidden="true" />
              <div className="arena-character">
                <CharacterPortrait profile={player} pose={state==='complete'?'clap':'idle'} />
              </div>
              <strong className="arena-name">{player.display_name ?? 'Participante'}</strong>
              {activity && state !== 'neutral' && <span className="arena-status">
                {statusLabel[state]}
              </span>}
              {disconnected && <span className="arena-offline">Sin conexión</span>}
            </li>;
          })}
        </ol>)}
      </div>
    </div>
    {seats.length === 0 && <p className="arena-empty">El plató espera a sus concursantes</p>}
  </section>;
}
