import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import './gameAudience.css';

/** Small crowd of face-only cardboard characters, never a 3D stage. */
export function GameAudience({players=[],activity,ranking,scene='writing'}) {
  const ranks=new Map((ranking??[]).map(row=>[row.player_id,row.rank]));
  if(!players.length)return null;
  return <section className="game-audience" data-scene={scene} aria-label="Jugadores de la partida">
    <ol className="game-audience-faces">
      {players.slice(0,25).map((player,index)=>{
        const id=player.id??player.player_id;
        const state=activity?.[id]??'neutral';
        const rank=ranks.get(id);
        const pose=rank===1?'victory':state==='complete'?'clap':'idle';
        return <li key={id} className="game-audience-player" data-status={state}
          data-rank={rank??undefined} data-offline={player.status==='disconnected'||undefined}
          style={{'--player-order':index}}>
          <span className="game-audience-face">
            <CharacterPortrait profile={player} pose={pose}/>
          </span>
          <strong title={player.display_name}>{player.display_name}</strong>
        </li>;
      })}
    </ol>
  </section>;
}
