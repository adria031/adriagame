import { useMemo } from 'react';
import QRCode from 'qrcode';
import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import { PartyBackground } from '../partyMedia/PartyMedia.jsx';
import './minimalLobby.css';

/**
 * Screen-only waiting room. The QR is generated from the actual player URL;
 * the only headline on TV is "Escanea el QR".
 * Players appear below as expressive heads, with no stage or presenter.
 */
export function MinimalLobby({ players = [], arrivals = [], url, canStart, disabled, onStart, motion }) {
  const {size,path} = useMemo(() => {
    const {modules} = QRCode.create(url,{errorCorrectionLevel:'M'});
    const commands=[];
    for(let y=0;y<modules.size;y++) for(let x=0;x<modules.size;x++) {
      if(modules.get(y,x)) commands.push(`M${x+4},${y+4}h1v1h-1z`);
    }
    return {size:modules.size+8,path:commands.join('')};
  },[url]);
  const recent = new Set(arrivals);
  return <section className="minimal-lobby" aria-labelledby="minimal-lobby-label">
    <PartyBackground phase="lobby" motion={motion} warmNext />
    <div className="lobby-atmosphere" aria-hidden="true">{Array.from({length:18},(_,i)=><i key={i} style={{"--x":`${(i*37+9)%100}%`,"--y":`${(i*23+12)%100}%`,"--delay":`${-i*1.7}s`,"--size":`${12+(i%5)*11}px`}} />)}</div>
    <div className="lobby-paper-world" aria-hidden="true"><i/><i/><i/><i/><i/><i/></div>
    <div className="minimal-lobby-core">
      <a className="minimal-lobby-qr" href={url} target="_blank" rel="noreferrer"
        aria-label="Abrir el acceso de jugadores desde este dispositivo">
        <svg viewBox={`0 0 ${size} ${size}`} shapeRendering="crispEdges" aria-hidden="true">
          <path fill="#fff" d={`M0 0H${size}V${size}H0Z`}/>
          <path fill="#21182b" d={path}/>
        </svg>
      </a>
      <h1 id="minimal-lobby-label">Escanea el QR</h1>
    </div>
    <div className="minimal-lobby-bottom">
      <ol className="minimal-lobby-faces" aria-label="Jugadores que se han unido">
        {players.map((player,index)=><li className="minimal-lobby-player" key={player.id}
          data-new={recent.has(player.id) || undefined}
          data-offline={player.status === 'disconnected' || undefined}
          style={{'--entrance-order':index}}>
          <span className="minimal-lobby-face"><CharacterPortrait profile={player} pose={recent.has(player.id)?'greet':'idle'}/></span>
          <span className="minimal-lobby-name">{player.display_name}</span>
        </li>)}
      </ol>
      <div className="minimal-lobby-host">
        {canStart && <button className="minimal-lobby-start" type="button" disabled={disabled}
          onClick={onStart}>Iniciar partida</button>}
      </div>
    </div>
  </section>;
}
