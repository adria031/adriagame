import { GameAudience } from './GameAudience.jsx';
import { MinimalLobby } from './MinimalLobby.jsx';

export function Stage({ players, connected, arrivals, code, url, disabled, onStart, game, gamePanel, startingLights, writingActivity, ranking = null, scene = 'intro', motion }) {
  if (!game && !startingLights) return <MinimalLobby players={players} arrivals={arrivals} url={url}
    motion={motion} canStart={connected > 0} disabled={disabled} onStart={onStart} />;
  return <section className="stage stage--show" aria-label="Partida">
    <div className="show-floor">{game ? gamePanel : startingLights}</div>
    <GameAudience key={game?.id ?? code} players={players} activity={writingActivity}
      ranking={ranking} scene={scene} />
  </section>;
}
