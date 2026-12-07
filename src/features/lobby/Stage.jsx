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
      <div className="stage-head">
        <h1 id="stage-title">{game ? `Ronda ${game.round_number}${fullMatch ? '/3' : ''}` : 'Salida'}</h1>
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
      <div className="stage-head"><h1 id="stage-title">Sala de espera</h1></div>
      <QRPanel url={url} code={code} />
      <StageRoster key={code} players={players} arrivals={arrivals} />
      <div className="lobby-deck">
        <div className="joke"><MicVocal size={20} aria-hidden="true" /><div><strong>Bruno</strong><p key={joke}>{joke}</p></div></div>
        <div className="start-area">
          <div className="lobby-note">{count}<span>{ADULT_NOTICE}</span></div>
          <button type="button" className="button button-primary start-button" disabled={!ready || disabled} onClick={onStart}>
            Jugar tres rondas {ready ? <Sparkles size={18} aria-hidden="true" /> : <ArrowUpRight size={18} aria-hidden="true" />}
          </button>
          {!ready && <p role="status">Esperando al primer jugador</p>}
        </div>
      </div>
    </section>
  );
}
