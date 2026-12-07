import { useEffect, useMemo, useState } from 'react';
import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import { Mic2 } from 'lucide-react';
import { arenaSeats } from './arenaSeats.js';
import { CAMERA_CUES, characterReactions, presenterMood } from './stageDirection.js';
import { ArenaWebGL } from './ArenaWebGL.jsx';
import { ShowVisualEffects } from './ShowVisualEffects.jsx';
import './arena.css';

const statusLabel = { pending:'Pensando', complete:'Enviado', neutral:'Esperando' };

export function StageArena({ players, activity, scene = 'intro', cueKey, tiedPlayerIds = [], motion = true, ranking = null }) {
  const seats = useMemo(() => arenaSeats(players), [players]);
  const profiles = useMemo(() => seats.map(({player}) => player), [seats]);
  const positions = useMemo(() => new Map((ranking ?? []).map(item => [item.player_id, item.rank])),[ranking]);
  const tied = useMemo(() => new Set(tiedPlayerIds), [tiedPlayerIds]);
  const sceneKey = useMemo(() => seats.map(({player}) => {
    const id=player.id ?? player.player_id;
    return `${id}:${activity?.[id] ?? 'neutral'}:${positions.get(id) ?? 0}:${tied.has(id)?1:0}`;
  }).join('|') + `:${scene}`, [seats, activity, positions, tied, scene]);
  const [camera, setCamera] = useState('wide');
  const [webglReady, setWebglReady] = useState(false);
  const [reducedMotion, setReducedMotion] = useState(false);
  useEffect(() => {
    const query = window.matchMedia('(prefers-reduced-motion: reduce)');
    const update = () => setReducedMotion(query.matches);
    update();
    query.addEventListener?.('change', update);
    return () => query.removeEventListener?.('change', update);
  }, []);
  const playMotion = motion && !reducedMotion;

  useEffect(() => {
    if (!playMotion || typeof window === 'undefined') {
      setCamera('wide');
      return;
    }
    const plan = CAMERA_CUES[scene] ?? CAMERA_CUES.intro;
    // Stage movement is transient; stale timers cannot leak into the next phase.
    const timeouts = plan.map(({ camera: next, ms }) =>
      window.setTimeout(() => setCamera(next), ms));
    return () => timeouts.forEach(window.clearTimeout);
  }, [scene, playMotion]);

  return <section className="arena show-visual-host" data-scene={scene} data-camera={camera} data-webgl={webglReady ? 'true' : undefined}
    data-writing={activity ? true : undefined}
    aria-label={`Gradas del plató con ${seats.length} participantes`}>
    <div className="arena-lights" aria-hidden="true"><i /><i /><i /></div>
    <ArenaWebGL players={profiles} motion={playMotion} sceneKey={sceneKey} onReady={setWebglReady} />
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
            const reaction = characterReactions({cue:scene,playerId:id,writingStatus:state,rank:medal,isTied:tied.has(id)});
            return <li className="arena-player" key={id}
              data-writing-status={activity ? state : undefined}
              data-medal={medal ?? undefined}
              data-spotlight={reaction.spotlight || undefined}
              data-pose={reaction.pose}
              data-disconnected={disconnected || undefined}
              style={{
                '--arc-lift': `${arcOffset}%`,
                '--arc-turn': `${angle}deg`,
                '--seat-index':slot,
              }}>
              <span className="arena-spotlight" aria-hidden="true" />
              <div className="arena-character">
                <CharacterPortrait profile={player} pose={reaction.pose} />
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
    <div className="arena-presenter arena-presenter--left" data-presenter="bruno" data-mood={presenterMood(scene, 'bruno')}>
      <Mic2 size={18} aria-hidden="true" /><strong>Bruno</strong>
    </div>
    <div className="arena-presenter arena-presenter--right" data-presenter="vera" data-mood={presenterMood(scene, 'vera')}>
      <Mic2 size={18} aria-hidden="true" /><strong>Vera</strong>
    </div>
    <ShowVisualEffects scene={scene} cueKey={cueKey} />
    {seats.length === 0 && <p className="arena-empty">El plató espera a sus concursantes</p>}
  </section>;
}
