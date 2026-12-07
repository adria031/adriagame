import { useEffect, useState } from 'react';
import { ArrowUpRight, MicVocal, Sparkles, UsersRound } from 'lucide-react';
import { ADULT_NOTICE } from '../answers/AdultNotice.jsx';
import { QRPanel } from './QRCode.jsx';
import { StageRoster } from './StageRoster.jsx';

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

export function Stage({ players, connected, arrivals, code, url, disabled, onStart, game, gamePanel, fullMatch, startingLights }) {
  const joke = useJoke();
  const ready = connected > 0;

  return (
    <section className={`stage ${ready ? 'stage-ready' : ''} ${fullMatch ? 'stage-match' : ''}`} aria-labelledby="stage-title">
      <QRPanel url={url} code={code} playing={Boolean(game)} />
      <div className="stage-head">
        <h1 id="stage-title">{game ? `Ronda ${game.round_number}${fullMatch ? '/3' : ''}` : 'Sala de espera'}</h1>
        <span className="stage-count" aria-live="polite">
          <UsersRound size={19} aria-hidden="true" />
          <strong>{connected}</strong> {connected === 1 ? 'conectado' : 'conectados'}
        </span>
      </div>
      <StageRoster key={game?.id ?? code} players={players} arrivals={arrivals} />
      <div className="stage-bottom">
        {game ? gamePanel : startingLights || <div className="joke"><MicVocal size={22} aria-hidden="true" /><p key={joke}>{joke}</p></div>}
        {!game && <div className="start-area">
          <p className="adult-caption">{ADULT_NOTICE}</p>
          <p aria-live="polite">{ready ? '¡Todo listo!' : 'Esperando a que se conecte alguien'}</p>
          <button type="button" className="button button-primary start-button" disabled={!ready || disabled} onClick={onStart}>
            Jugar tres rondas {ready ? <Sparkles size={18} aria-hidden="true" /> : <ArrowUpRight size={18} aria-hidden="true" />}
          </button>
        </div>}
      </div>
    </section>
  );
}
