import { useState } from 'react';
import { WaitScreen } from '../mobile/Screens.jsx';
import { MobileStage } from '../stage/Stage.jsx';
import { GameTimer } from '../components/GameTimer.jsx';
import { Drawing } from '../dibujalo/Drawing.jsx';
import { asset } from '../adapters/media.js';
import { PARADE_SECONDS, PARADE_INTRO } from '../../features/fiesta/presenter.js';
import { AWARDS, CATEGORY, MODE_LABEL, Star } from './FiestaTv.jsx';
import { HOWTO, countdownLabel } from '../../features/fiesta/howto.js';
import styles from './fiestaMobile.module.css';

const fiestaAsset = name => asset('fiesta', name + '.png');

function Me({ me, children }) {
  return <section className={styles.me}>
    <p className={styles.position}>{me.rank}.º</p>
    <p className={styles.total}><Star small /> {me.stars} estrellas</p>
    {children}
  </section>;
}

function Vote({ view, send }) {
  const [busy, setBusy] = useState(null);
  const [error, setError] = useState('');
  const final = view.final;
  const options = final.candidates.filter(candidate => !candidate.mine);
  if (final.voted) return <p className={styles.sent} role="status">¡Voto enviado! Mira la tele.</p>;
  if (!options.length) return <p className={styles.sent}>Esta vez no votas: ¡el candidato es tuyo!</p>;
  async function vote(id) {
    if (busy) return;
    setBusy(id);
    setError('');
    try { await send('vote', id); } catch (failure) { setError(failure.message.includes('CLOSED') ? 'Se acabó el tiempo.' : 'No se pudo enviar el voto.'); setBusy(null); }
  }
  return <div className={styles.vote}>
    {options.map(candidate => <button key={candidate.id} type="button" className={styles.option}
      disabled={Boolean(busy)} data-busy={busy === candidate.id} onClick={() => void vote(candidate.id)}>
      {final.category === 'respuesta' && <>
        <small>{candidate.payload.prompt}</small>
        <strong>{candidate.payload.lines?.length ? candidate.payload.lines.join(' · ') : candidate.payload.text}</strong>
      </>}
      {final.category === 'dibujo' && <>
        <span className={styles.drawing}><Drawing strokes={candidate.payload.drawing} /></span>
        <small>«{candidate.payload.phrase}»</small>
      </>}
      {final.category === 'mentira' && <>
        <small>{candidate.payload.prompt}</small>
        <strong>{candidate.payload.lie}</strong>
      </>}
      {final.category === 'patinazo' && <>
        <small>{candidate.payload.prompt}</small>
        <strong>{candidate.payload.wrong}</strong>
      </>}
    </button>)}
    {error && <p role="alert">{error}</p>}
  </div>;
}

// El mando del jugador durante La Gran Fiesta. Cada jugador ve solo lo suyo.
export function FiestaMobile({ fiesta }) {
  const { view, send, remaining, elapsed } = fiesta;
  const me = view.players.find(player => player.player_id === view.me);
  const [dropping, setDropping] = useState(null);
  const wait = (title, detail, children) => <MobileStage><WaitScreen player={me} title={title} detail={detail}>{children}</WaitScreen></MobileStage>;
  if (!me) return wait('Mira la tele');
  switch (view.phase) {
    case 'countdown': return <MobileStage><section className={styles.countdownScreen}>
      <p>La Gran Fiesta empieza en…</p>
      <strong className={styles.countdown} key={countdownLabel(elapsed)}>{countdownLabel(elapsed)}</strong>
    </section></MobileStage>;
    case 'howto': return <MobileStage><section className={styles.howto}>
      <h1>Cómo se juega a {MODE_LABEL[view.stage?.mode]}</h1>
      <ol>{(HOWTO[view.stage?.mode] ?? []).map(step => <li key={step.title}>
        <strong>{step.title}</strong><span>{step.text}</span></li>)}</ol>
      {view.stage?.doubled && <p className={styles.sent}>¡Este juego vale doble!</p>}
    </section></MobileStage>;
    case 'welcome': return wait('¡Bienvenido a La Gran Fiesta!', 'Cuatro juegos, una bola y un solo campeón.');
    case 'parade': {
      const players = [...view.players].sort((a, b) => a.seat - b.seat);
      const current = players[Math.min(players.length - 1, Math.floor(Math.max(0, elapsed - PARADE_INTRO * 1000) / (PARADE_SECONDS * 1000)))];
      return current?.player_id === me.player_id ? <MobileStage><section className={styles.spotlight}>
        <WaitScreen player={me} title="¡Te están presentando!" detail="Saluda, que te mira todo el mundo." />
      </section></MobileStage> : wait('Mira la tele', 'Conoce a los concursantes.');
    }
    case 'rules': return wait('Mira la tele', 'Las reglas, en un momento.');
    case 'ball': {
      const dropper = view.players.find(player => player.player_id === view.ball?.dropper);
      if (dropper?.player_id !== me.player_id) return wait('Mira la tele', `${dropper?.display_name ?? 'Alguien'} suelta la bola.`);
      return <MobileStage><section className={styles.drop}>
        <h1>¡Te toca!</h1>
        <button type="button" className={styles.dropButton} disabled={dropping === view.version} onClick={async () => {
          setDropping(view.version);
          try { await send('drop'); } catch { setDropping(null); }
        }}>¡Suelta la bola!</button>
        <GameTimer remaining={remaining} paused={view.paused} />
        <p>Si no la sueltas, cae sola.</p>
      </section></MobileStage>;
    }
    case 'drop': return wait('¡Allá va!', 'La bola decide el siguiente juego.');
    case 'surprise': return <MobileStage><section className={styles.surprise}>
      <img src={fiestaAsset('rotulo_' + view.ball?.target)} alt="" />
      <h1>{view.ball?.target === 'doble' ? '¡Doble o nada!' : '¡Rebote!'}</h1>
    </section></MobileStage>;
    case 'announce': return wait(MODE_LABEL[view.stage?.mode] ?? 'Mira la tele', view.stage?.doubled ? '¡Este juego vale doble!' : 'Prepárate.');
    case 'playing': return wait('¡Fin del juego!', 'Contando estrellas…');
    case 'standings': return <MobileStage><Me me={me}>
      <p className={styles.gain}>+{me.gained} <Star small /> en este juego</p>
    </Me></MobileStage>;
    case 'final_intro': return wait('¡La gran final!', 'Vas a votar los mejores momentos de la noche.');
    case 'final_show': return wait(CATEGORY[view.final.category].title, 'Mira los candidatos en la tele.');
    case 'final_vote': return <MobileStage><section className={styles.final}>
      <header><h1>{CATEGORY[view.final.category].title}</h1><GameTimer remaining={remaining} paused={view.paused} /></header>
      <Vote key={view.final.category} view={view} send={send} />
    </section></MobileStage>;
    case 'final_reveal': {
      const mine = view.final.candidates.filter(candidate => candidate.author_id === me.player_id && candidate.stars > 0);
      return wait('Mira la tele', mine.length ? `¡Tu candidato gana +${Math.max(...mine.map(item => item.stars))} estrellas!` : 'Se descubren los autores.');
    }
    case 'podium': case 'awards': return wait('Mira la tele', '¿Quién gana La Gran Fiesta?');
    case 'finished': {
      const mine = (view.awards ?? []).filter(award => award.players.includes(me.player_id));
      return <MobileStage><Me me={me}>
        {view.series_no > 1 && <p className={styles.gain}>Campeonato: <Star small /> {me.series_stars}</p>}
        {mine.length > 0 && <ul className={styles.awards}>{mine.map(award => <li key={award.award}>
          <img src={fiestaAsset('premio_' + award.award)} alt="" />{AWARDS[award.award].title}</li>)}</ul>}
        <p>El anfitrión decide si hay otra Fiesta.</p>
      </Me></MobileStage>;
    }
    default: return wait('Mira la tele');
  }
}
