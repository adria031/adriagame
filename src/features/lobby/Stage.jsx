import { useEffect, useState } from 'react';
import { ArrowUpRight, MicVocal, Sparkles, UsersRound } from 'lucide-react';
import { ADULT_NOTICE } from '../answers/AdultNotice.jsx';
import { QRPanel } from './QRCode.jsx';
import { StageRoster } from './StageRoster.jsx';
import { StageArena } from './StageArena.jsx';

const jokes = [
  'En mi testamento he dejado una deuda a cada uno. Para que nadie se sienta apartado.',
  'La funeraria me ofreció un plan de fidelidad. Me pareció optimista.',
  'Mi familia tiene un grupo para organizar la herencia. Lo incómodo es que todavía estoy dentro.',
  'El seguro me cubre los accidentes. Las decisiones que los provocan son cosa mía.',
];

function useJoke() {
  const [index, setIndex] = useState(0);
  useEffect(() => {
    let timer;
    function changeLater() {
      timer = setTimeout(() => {
        const offset = 1 + Math.floor(Math.random() * (jokes.length - 1));
        setIndex((current) => (current + offset) % jokes.length);
        changeLater();
      }, 15000 + Math.floor(Math.random() * 10001));
    }
    changeLater();
    return () => clearTimeout(timer);
  }, []);
  return jokes[index];
}

export function Stage({ players, connected, arrivals, code, url, disabled, onStart, game, gamePanel, fullMatch, startingLights, writingActivity, motion = true, ranking = null, scene = 'intro', cueKey, tiedPlayerIds = [] }) {
  const joke = useJoke();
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
  return (
    <section className={`stage stage--lobby ${ready ? 'stage-ready' : ''}`} aria-labelledby="stage-title">
      <div className="arcade-lobby-head">
        <span className="arcade-kicker">PARTY GAME / MULTIJUGADOR LOCAL</span>
        <h1 id="stage-title">QUE EMPIECE <em>EL CAOS.</em></h1>
        <p>Tu móvil es el mando. La pantalla es el campo de batalla.</p>
      </div>
      <div className="arcade-lobby-main">
        <QRPanel url={url} code={code} />
        <div className="arcade-lobby-side">
          <div className="arcade-side-heading"><span className="arcade-live-dot" /> JUGADORES EN SALA <b>{connected}/25</b></div>
          <StageRoster key={code} players={players} arrivals={arrivals} />
        </div>
      </div>
      <div className="lobby-deck">
        <div className="joke"><MicVocal size={20} aria-hidden="true" /><div><strong>Bruno</strong><p key={joke}>{joke}</p></div></div>
        <div className="start-area">
          <div className="lobby-note">{count}<span>{ADULT_NOTICE}</span></div>
          <button type="button" className="button button-primary start-button" disabled={!ready || disabled} onClick={onStart}>
            {ready ? 'INICIAR PARTIDA' : 'ESPERANDO JUGADORES'} {ready ? <Sparkles size={18} aria-hidden="true" /> : <ArrowUpRight size={18} aria-hidden="true" />}
          </button>
          {!ready && <p role="status">Esperando al primer jugador</p>}
        </div>
      </div>
    </section>
  );
}
