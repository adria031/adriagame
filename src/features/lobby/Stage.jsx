import { UsersRound } from 'lucide-react';
import { StageArena } from './StageArena.jsx';
import { MinimalLobby } from './MinimalLobby.jsx';

export function Stage({ players, connected, arrivals, code, url, disabled, onStart, game, gamePanel, fullMatch, startingLights, writingActivity, motion = true, ranking = null, scene = 'intro', cueKey, tiedPlayerIds = [] }) {
  const ready = connected > 0;

  const onAir = game || startingLights;
  const count = <span className="stage-count" aria-live="polite">
    <UsersRound size={17} aria-hidden="true" />
    <strong>{connected}</strong> {connected === 1 ? 'conectado' : 'conectados'}
  </span>;
  if (onAir) return (
    <section className="stage stage--show" aria-labelledby="stage-title">
      <div className="stage-head arcade-hud">
        <div className="arcade-round"><span className="arcade-eyebrow">MODO CONCURSO</span>
          <h1 id="stage-title">{game ? `RONDA ${game.round_number}${fullMatch ? ' / 3' : ''}` : 'PREPARADOS'}</h1>
        </div>
        <div className="arcade-progress" aria-label="Progreso de rondas">
          {[1,2,3].map(round => <span key={round} data-completed={round <= (game?.round_number ?? 0)}>0{round}</span>)}
        </div>
        {count}
      </div>
      <div className="show-floor">{game ? gamePanel : startingLights}</div>
      <div className="presenter-marks" aria-hidden="true"><span /><span /></div>
      <StageArena key={game?.id ?? code} players={players} activity={writingActivity} ranking={ranking}
        scene={scene} cueKey={cueKey} tiedPlayerIds={tiedPlayerIds} motion={motion} />
    </section>
  );
  return <MinimalLobby players={players} arrivals={arrivals} url={url}
    canStart={ready} disabled={disabled} onStart={onStart} />;
}
