import { useEffect, useState } from 'react';
import { ArrowUpRight, MicVocal, Sparkles, UsersRound } from 'lucide-react';
import { Avatar, DEMO_PLAYERS } from './avatars.jsx';
import { MAX_PLAYERS, MIN_PLAYERS } from './session.js';

const jokes = [
  '¿Qué hace una abeja en el gimnasio? ¡Zum-ba!',
  'He intentado organizar un torneo de escondite. Los mejores jugadores no aparecen nunca.',
  'Mi móvil me conoce demasiado. Ya me sugiere la excusa antes de que llegue tarde.',
  'Mi plan de ahorro consiste en mirar la cuenta con los ojos cerrados.',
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

export function Stage({ count, arrivals, onStart }) {
  const joke = useJoke();
  const ready = count >= MIN_PLAYERS;
  const full = count === MAX_PLAYERS;
  const remaining = MIN_PLAYERS - count;

  return (
    <section className={`stage ${ready ? 'stage-ready' : ''} ${full ? 'stage-full' : ''}`} aria-labelledby="stage-title">
      <div className="spotlights" aria-hidden="true"><i /><i /><i /></div>
      <div className="stage-head">
        <div><h1 id="stage-title">Sala de espera</h1><p>El concurso está a punto de empezar.</p></div>
        <span className="stage-count" aria-live="polite"><UsersRound size={19} aria-hidden="true" /><strong>{count}</strong><span> / {MAX_PLAYERS}</span></span>
      </div>
      <div className="contestants">
        {count === 0 && <div className="empty-stage"><MicVocal size={34} aria-hidden="true" /><p>El escenario te espera</p></div>}
        <ul className="contestant-grid" aria-label="Participantes de demostración">
          {DEMO_PLAYERS.slice(0, count).map(({ name, avatar }, index) => (
            <li className={arrivals.includes(index) ? 'contestant arriving' : 'contestant'} key={name}>
              <div className="contestant-avatar" style={{ '--avatar-bg': avatar.bg }}><Avatar avatar={avatar} /></div>
              <span>{name}</span>
            </li>
          ))}
        </ul>
        {!!arrivals.length && <div className="confetti" key={arrivals.join(',')} aria-hidden="true">
          {Array.from({ length: 16 }, (_, index) => <i key={index} style={{ '--i': index, '--x': `${((index * 47) % 310) - 155}px`, '--y': `${55 + (index * 19) % 130}px`, '--spin': `${index * 73}deg` }} />)}
        </div>}
      </div>
      <div className="stage-bottom">
        <div className="joke"><MicVocal size={22} aria-hidden="true" /><p key={joke}>{joke}</p></div>
        <div className="start-area">
          <p aria-live="polite">{full ? '¡Aforo completo!' : ready ? '¡Todo listo!' : remaining === 1 ? 'Falta 1 jugador' : `Faltan ${remaining} jugadores`}</p>
          <button type="button" className="button button-primary start-button" disabled={!ready} onClick={onStart}>
            ¡Empezar partida! {ready ? <Sparkles size={18} aria-hidden="true" /> : <ArrowUpRight size={18} aria-hidden="true" />}
          </button>
        </div>
      </div>
    </section>
  );
}
