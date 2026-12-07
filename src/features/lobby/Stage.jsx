import { useEffect, useState } from 'react';
import { ArrowUpRight, MicVocal, Sparkles, UsersRound } from 'lucide-react';
import { ADULT_NOTICE } from '../answers/AdultNotice.jsx';
import { Avatar, AVATARS } from './avatars.jsx';
import { QRPanel } from './QRCode.jsx';
import { MIN_PLAYERS } from './session.js';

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

export function Stage({ players, counts, arrivals, code, url, disabled, onStart, game, gamePanel }) {
  const joke = useJoke();
  const { connected, occupied, max } = counts ?? {};
  const ready = connected >= MIN_PLAYERS;
  const full = game ? players.length === 16 : occupied === max;
  const remaining = MIN_PLAYERS - connected;

  return (
    <section className={`stage ${ready ? 'stage-ready' : ''} ${full ? 'stage-full' : ''}`} aria-labelledby="stage-title">
      <QRPanel url={url} code={code} playing={Boolean(game)} />
      <div className="stage-head">
        <h1 id="stage-title">{game ? `Partida iniciada · Ronda ${game.round_number}` : 'Sala de espera'}</h1>
        <span className="stage-count" aria-live="polite"><UsersRound size={19} aria-hidden="true" /><strong>{game ? players.length : connected}</strong>{!game && <span> / {max}</span>}</span>
      </div>
      <div className="contestants">
        {players.length === 0 && <div className="empty-stage"><MicVocal size={34} aria-hidden="true" /><p>El escenario te espera</p></div>}
        <ul className={players.length > 8 ? 'contestant-grid is-two-rows' : 'contestant-grid'} aria-label="Participantes de la sala">
          {players.map(({ id, display_name: name, avatar_id: avatarId, status }, index) => (
            <li className={arrivals.includes(id) ? 'contestant arriving' : 'contestant'} key={id} style={{ '--seat': index }} data-disconnected={status === 'disconnected' || undefined}>
              <div className="contestant-avatar"><Avatar avatar={AVATARS.find(({ id }) => id === avatarId) ?? AVATARS[0]} /></div>
              <span>{name}{status === 'disconnected' && <span className="connection-label"> · Sin conexión</span>}</span>
            </li>
          ))}
        </ul>
        {!!arrivals.length && <div className="confetti" key={arrivals.join(',')} aria-hidden="true">
          {Array.from({ length: 16 }, (_, index) => <i key={index} style={{ '--i': index, '--x': `${((index * 47) % 310) - 155}px`, '--y': `${55 + (index * 19) % 130}px`, '--spin': `${index * 73}deg` }} />)}
        </div>}
      </div>
      <div className="stage-bottom">
        {game ? gamePanel : <div className="joke"><MicVocal size={22} aria-hidden="true" /><p key={joke}>{joke}</p></div>}
        {!game && <div className="start-area">
          <p className="adult-caption">{ADULT_NOTICE}</p>
          <p aria-live="polite">{ready ? (full ? '¡Aforo completo!' : '¡Todo listo!') : remaining === 1 ? 'Falta 1 jugador conectado' : `Faltan ${remaining} jugadores conectados`}</p>
          <button type="button" className="button button-primary start-button" disabled={!ready || disabled} onClick={onStart}>
            ¡Empezar partida! {ready ? <Sparkles size={18} aria-hidden="true" /> : <ArrowUpRight size={18} aria-hidden="true" />}
          </button>
        </div>}
      </div>
    </section>
  );
}
