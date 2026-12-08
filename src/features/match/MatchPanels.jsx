import { useEffect, useRef, useState } from 'react';
import { CheckCircle2, Flag, Radio, Timer } from 'lucide-react';
import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import { Scoreboard } from './Scoreboard.jsx';
import { RoundBumper } from './RoundBumper.jsx';
import { ShowVisualEffects } from '../lobby/ShowVisualEffects.jsx';
import { PlayerPostgamePanel } from './PostgamePanels.jsx';
import { PlayerPodiumTiePanel } from './PodiumTiePanels.jsx';
import { matchHostControl, matchRemaining, matchSubmit } from './matchSession.js';

import { PartyBackground, PartyImage, PartyTransition, PreloadDuelArt } from '../partyMedia/PartyMedia.jsx';

const outcomes = {
  winner: '¡Tenemos ganador!',
  tie: 'Empate',
  forfeit: 'Victoria por incomparecencia',
  no_answers: 'Sin respuestas',
  no_votes: 'Sin votos',
};
const introductions = new Set(['question', 'option_a', 'option_b']);
export function isDuelScene(phase) {
  return introductions.has(phase) || phase === 'voting' || phase === 'reveal';
}

const phaseTitle = {
  question: 'El duelo',
  option_a: 'El duelo',
  option_b: 'El duelo',
  answering: 'Tiempo de respuestas',
  voting: 'Votación abierta',
  reveal: 'El veredicto',
  round_result: 'Clasificación de la ronda',
  finished: 'Podio final',
};

function useMatchClock(view) {
  const [, tick] = useState(0);
  const deadline = view.game.phase_deadline;
  useEffect(() => {
    if (!deadline) return;
    const interval = setInterval(() => tick(value => value + 1), 200);
    return () => clearInterval(interval);
  }, [deadline]);
  return matchRemaining(view, performance.now());
}

export function StartingLights({ lit, motion }) {
  return <section className="show-start game-countdown"><PartyTransition scene="start" motion={motion} /><h2>¡A jugar!</h2><p>Responde con ingenio desde tu móvil. Vota la respuesta más divertida. ¡Gana quien consiga más puntos!</p><strong key={lit} role="status" className="countdown-number">{6-lit}</strong></section>;
}

function MatchClock({ remaining, paused }) {
  if (remaining === null) return null;
  const seconds = Math.ceil(remaining / 1000);
  return <div className="show-clock" data-urgent={seconds <= 5 && !paused}>
    <Timer aria-hidden="true" size={19} />
    {paused && <strong role="status">En pausa</strong>}
    <span role="timer" aria-label="Tiempo restante">{seconds} s</span>
  </div>;
}

function Verdict({ duel }) {
  const title = duel.outcome === 'winner'
    ? `¡Gana ${duel.options.find(option => option.option === duel.winner)?.author_name ?? duel.winner}!`
    : outcomes[duel.outcome];
  return <p className="show-verdict" data-outcome={duel.outcome}>
    {title}
  </p>;
}

const mobileBubbleByOption = {
  A: { normal: 'tarjeta_bocadillo_rosa.png', lost: 'tarjeta_bocadillo_rosa_perdedora.png' }, // left tail
  B: { normal: 'tarjeta_bocadillo_azul.png', lost: 'tarjeta_bocadillo_azul_perdedora.png' }, // right tail
};

function DuelCardArt({ option, lost = false, bubble = false }) {
  const color = option === 'A' ? 'rosa' : 'azul';
  const suffix = lost ? '_perdedora' : '';
  const card = `tarjeta_nube_${color}${suffix}.png`;
  const mobileArt = bubble ? mobileBubbleByOption[option]?.[lost ? 'lost' : 'normal'] : undefined;
  return <PartyImage className="party-card-art"
    file={mobileArt ?? card}
    fallback={bubble ? card : undefined} />;
}

function Duel({ duel, phase, sequential, participants = [], mobile = false }) {
  const revealed = phase === 'reveal';
  const total = revealed ? duel.options.reduce((sum, option) => sum + option.votes, 0) : 0;
  return <article className="show-duel" data-duel-phase={phase} data-sequential={sequential || undefined}>
    <h3>{duel.question}</h3>
    {revealed && <><Verdict duel={duel} />{duel.outcome === "winner" && <div className="party-confetti" aria-hidden="true">{Array.from({length:24},(_,i)=><i key={i} style={{"--confetti-x":`${(i*37)%100}%`,"--confetti-delay":`${(i%8)*45}ms`,"--confetti-turn":`${i*79}deg`}}/>)}</div>}</>}
    {!mobile && !revealed && duel.options.length === 2 && <PartyImage className="party-versus" file="vs.png" />}
    {duel.options.length > 0 && <div className="show-options arcade-battle-options">
      {duel.options.map(option => <section key={option.option} data-option={option.option}
        data-highlight={revealed && (duel.winner === option.option || duel.outcome === 'tie')}
        aria-label={`Respuesta ${option.option}`} className="show-option" id={`option-${duel.duel_id}-${option.option}`}>
        <DuelCardArt option={option.option} bubble={mobile} lost={revealed && duel.outcome === 'winner' && duel.winner !== option.option} />
        {revealed && duel.outcome === 'winner' && duel.winner === option.option && <>
          <PartyImage className="party-rays" file="destello_ganadora.png" />
          <PartyImage className="party-crown" file="corona_ganadora.png" />
        </>}
        <span className="option-letter" aria-hidden="true">{option.option}</span>
        {option.lines?.length
          ? <ol className="match-remates">{option.lines.map((line, index) => <li key={index}>{line}</li>)}</ol>
          : <p className="option-text">{option.text ?? 'Sin respuesta'}</p>}
        {revealed && <div className="option-result">
          <div className="option-score">{!option.is_house && participants.find(p=>p.player_id===option.author_id || p.display_name===option.author_name) && <span className="duel-reveal-face"><CharacterPortrait profile={participants.find(p=>p.player_id===option.author_id || p.display_name===option.author_name)} pose={duel.winner===option.option?"victory":"idle"}/></span>}<strong>{option.author_name}</strong>
            <span>{option.votes} {option.votes === 1 ? 'voto' : 'votos'}{!option.is_house && ` · ${option.points} pts`}</span></div>
          {total > 0 && <meter className="vote-meter" min={0} max={total} value={option.votes}
            aria-label={`Votos de ${option.author_name}: ${option.votes} de ${total}`} />}
        </div>}
      </section>)}
    </div>}
  </article>;
}

export function HostMatchPanel({ view, disabled, lights, onAction, motion }) {
  const { match, game } = view;
  const remaining = useMatchClock(view);
  const control = matchHostControl(view, remaining);
  const intro = introductions.has(match.phase);
  const autoAdvance = control === 'advance' && (remaining === 0 ||
    (match.phase === 'voting' && match.all_voted) ||
    (match.phase === 'answering' && match.all_answered) || remaining === null || match.phase === 'round_result' || match.phase === 'reveal');
  const sceneKey = `${game.id}/${game.round_number}/${isDuelScene(match.phase) ? "duel" : match.phase}/${match.duels?.[0]?.duel_id ?? match.step}`;
  const actions = useRef(onAction);
  useEffect(() => { actions.current = onAction; }, [onAction]);

  useEffect(() => {
    if (!autoAdvance || disabled || lights) return;
    const timeout = setInterval(() => void actions.current('advance', game), match.phase === 'round_result' ? 10000 : match.phase === 'reveal' ? 7000 : match.phase === 'question' ? 2000 : 1200);
    return () => clearInterval(timeout);
  }, [autoAdvance, disabled, lights, game.id, game.phase_version, match.phase]);

  if (lights > 0) return <StartingLights lit={lights} motion={motion} />;

  const final = match.phase === 'finished';
  const nextRound = match.phase === 'round_result' && game.round_number < 3;
  const label = control === 'resume' ? 'Reanudar' : control === 'pause' ? 'Pausar'
    : nextRound ? 'Lanzar siguiente ronda' : match.phase === 'round_result' ? 'Mostrar podio' : 'Avanzar';
  const triple = match.contest && game.round_number === 3;
  const fullscreenDuel = isDuelScene(match.phase);
  return <section className={`match-board show-board ${fullscreenDuel ? 'show-visual-host' : ''}`} data-phase={match.phase} data-triple={triple || undefined}
    aria-labelledby="show-phase">
    <PartyBackground phase={match.phase} motion={motion} warmNext />
    {match.phase === 'answering' && <PreloadDuelArt />}
    {fullscreenDuel && <ShowVisualEffects
      scene={match.phase === 'reveal' ? 'reveal' : match.phase === 'voting' ? 'voting' : 'question'}
      cueKey={`${game.id}:${game.round_number}:${match.phase}:${match.duels?.[0]?.duel_id ?? match.step}`} />}
    <header className="show-phase">
      <div>
        <h2 id="show-phase">{phaseTitle[match.phase]}</h2>
        {fullscreenDuel && <span className="show-round">Ronda {game.round_number}/3</span>}
        {triple && <span className="show-final-tag">Final · Tres remates · Puntuación ×3</span>}
      </div>
      {(!intro || match.paused) && <MatchClock remaining={remaining} paused={match.paused} />}
    </header>
    <div key={sceneKey} className="show-scene" data-transition-phase={match.phase}>
      <PartyTransition scene={fullscreenDuel ? 'question' : match.phase} motion={motion} />
      {match.phase === 'round_result' && <RoundBumper round={game.round_number} />}
      {match.progress && <div className="writing-layout" data-standings={Boolean(match.writing && match.phase !== "answering")}>
        <div className="answer-scoreboard">
          <h3 className="writing-headline">¡A escribir!</h3>
          <div className="writing-cast">{view.participants.map((profile,i)=><div key={profile.player_id} style={{"--cast-delay":`${i*120}ms`}}><CharacterPortrait profile={profile}/><span>{profile.display_name}</span></div>)}</div>
          <p><strong>{match.progress.submitted}<small> / {match.progress.expected}</small></strong><span>Respuestas recibidas</span></p>
          <progress aria-label="Respuestas recibidas" value={match.progress.submitted} max={Math.max(1, match.progress.expected)} />
          <p>Escribe tu respuesta en el móvil</p>
        </div>
        {match.writing && match.phase !== "answering" && <aside className="writing-standings" aria-labelledby="writing-standings-title">
          <h3 id="writing-standings-title">Marcador en directo</h3>
          <Scoreboard ranking={match.writing.standings} participants={view.participants} compact />
        </aside>}
      </div>}
      {match.duels && <div className="show-duels" data-sequential={match.sequential || undefined}>
        {match.duels.map(duel => <Duel key={duel.duel_id} duel={duel} phase={match.phase} sequential={match.sequential} participants={view.participants} />)}
      </div>}
      {match.ranking && <Scoreboard ranking={match.ranking} participants={view.participants} final={final} previousRanks={match.previous_ranks} />}
      {match.ranking && view.championship?.available && <section className="championship-standings" aria-label="Clasificación del campeonato">
        <h3>Campeonato · Partida {view.championship.game_number}</h3>
        <Scoreboard ranking={view.championship.ranking} participants={view.participants} />
      </section>}
    </div>
    {(control || final) && <footer className="show-desk">
      {control && <button className="button button-secondary" type="button" disabled={disabled}
        onClick={() => void onAction(control, game)}>{label}</button>}
      {control === 'pause' && <button className="button button-secondary" disabled={disabled} onClick={() => void onAction('advance', game)}>Avanzar</button>}
    </footer>}
  </section>;
}

function AnswerForm({ question, open, onRefresh, client, paused }) {
  const count = question.lines_required ?? 1;
  const [drafts, setDrafts] = useState(() => Array(count).fill(''));
  const entry = useSubmission(client, question.duel_id, 'answer', onRefresh);
  if (question.submitted || entry.accepted) return <div className="phone-wait" role="status">
    <CheckCircle2 size={48} aria-hidden="true" /><strong>¡Respuesta enviada!</strong><p>Esperando al resto…</p>
  </div>;
  const trimmed = drafts.map(draft => draft.trim());
  const ready = open && !entry.busy && trimmed.every(Boolean);
  return <form className="mando-form phone-writing" onSubmit={event => {
    event.preventDefault();
    if (ready) void entry.send(count === 3 ? JSON.stringify(trimmed) : trimmed[0]);
  }}>
    <div className="mando-fields">
      <h2 className="phone-question">{question.question}</h2>
      {drafts.map((draft, index) => <div className="mando-field" key={index}>
        <label htmlFor={`match-answer-${index}`}>{count === 3 ? `Remate ${index + 1}` : 'Tu respuesta'}</label>
        <textarea id={`match-answer-${index}`} value={draft} placeholder="Escribe algo divertido…" maxLength={200} rows={count === 3 ? 2 : 4}
          readOnly={!open || entry.busy} aria-describedby={`match-count-${index}`}
          onChange={event => setDrafts(previous => previous.map((value, i) => i === index ? event.target.value : value))} />
        <small id={`match-count-${index}`}>{draft.length}/200</small>
      </div>)}
      {entry.error && <p className="field-error" role="status">{entry.error.message}</p>}
    </div>
    <div className="mando-dock">
      {!open && <span role="status">{paused ? 'La partida está en pausa.' : 'Se acabó el tiempo.'}</span>}
      <button className="button button-primary" disabled={!ready}>
        {entry.busy ? 'Enviando…' : count === 3 ? '¡Enviar los tres!' : '¡Enviar!'}
      </button>
    </div>
  </form>;
}

function useSubmission(client, duelId, kind, onRefresh) {
  const [busy, setBusy] = useState(false);
  const [accepted, setAccepted] = useState(null);
  const [error, setError] = useState(null);
  const sending = useRef(false);

  async function send(value) {
    if (sending.current || accepted !== null) return;
    sending.current = true;
    setBusy(true);
    setError(null);
    try {
      await matchSubmit(client, duelId, kind, value);
      setAccepted(value);
    } catch (failure) {
      setError(failure);
    } finally {
      try {
        await onRefresh();
      } finally {
        sending.current = false;
        setBusy(false);
      }
    }
  }
  return { busy, accepted, error, send };
}

function Ballot({ duel, open, client, onRefresh, sequential, phase = 'voting' }) {
  const entry = useSubmission(client, duel.duel_id, 'vote', onRefresh);
  const vote = duel.my_vote ?? entry.accepted;
  const canAct = phase === 'voting' && !vote && duel.can_vote;
  return <div className="phone-ballot">
    {canAct ? <>
      <h2 className="phone-question">{duel.question}</h2>
      <div className="phone-choices">{duel.options.map(option => <button key={option.option} type="button" className="phone-choice" data-option={option.option} disabled={!open || entry.busy} onClick={() => void entry.send(option.option)}>
        <DuelCardArt option={option.option} bubble />
        {option.lines?.length ? option.lines.map((line,i)=><span key={i}>{line}</span>) : option.text ?? 'Sin respuesta'}
      </button>)}</div>
    </> : <div className="phone-wait" role="status"><strong>{vote ? '¡Voto enviado!' : 'Mira la pantalla'}</strong><p>{vote ? 'Esperando al resto…' : 'El duelo continúa en la tele.'}</p></div>}
    {entry.error && <p className="field-error" role="alert">{entry.error.message}</p>}
  </div>;
}

export function PlayerMatchPanel({ view, client, onRefresh, headingRef, syncError }) {
  const { match, game } = view;
  const remaining = useMatchClock(view);
  const open = !match.paused && remaining > 0;
  const intro = introductions.has(match.phase);
  const viewportRef = useRef(null);

  useEffect(() => {
    const element = viewportRef.current;
    const viewport = window.visualViewport;
    if (!viewport) return;
    function fitVisibleWindow() {
      if (viewport.scale !== 1) return;
      element.style.setProperty('--mando-height', `${viewport.height}px`);
      element.style.setProperty('--mando-top', `${viewport.offsetTop}px`);
      const focused = document.activeElement;
      if (focused instanceof HTMLTextAreaElement && element.contains(focused)) {
        focused.scrollIntoView({ block: 'nearest' });
      }
    }
    fitVisibleWindow();
    viewport.addEventListener('resize', fitVisibleWindow);
    viewport.addEventListener('scroll', fitVisibleWindow);
    return () => {
      viewport.removeEventListener('resize', fitVisibleWindow);
      viewport.removeEventListener('scroll', fitVisibleWindow);
    };
  }, []);

  return <div className="mando party-phone" ref={viewportRef} data-phase={match.phase}>
    <PartyBackground phase={match.phase} />
    {match.phase === 'answering' && <PreloadDuelArt />}
    <header className="mando-status">
      <div><span>Ronda {game.round_number}/3</span>
        <h1 id="player-game-title" ref={headingRef} tabIndex={-1}>{phaseTitle[match.phase]}</h1></div>
      {(!intro || match.paused) && <MatchClock remaining={remaining} paused={match.paused} />}
    </header>
    {syncError && <p className="mando-error" role="status">{syncError.message}</p>}
    <div key={`${game.id}/${game.round_number}/${match.phase}/${match.duels?.[0]?.duel_id ?? match.step}`} className="mando-content" data-flow={intro || match.phase === 'answering' ? 'single' : undefined}>
      {match.phase === 'answering' && (match.my_question
        ? <AnswerForm key={match.my_question.duel_id} question={match.my_question} open={open}
          client={client} onRefresh={onRefresh} paused={match.paused} />
        : <div className="mando-confirmed"><Radio aria-hidden="true" size={30} /><p>Descansas en esta ventana. Mira la pantalla.</p></div>)}
      {intro && <div className="phone-wait"><CharacterPortrait profile={view.participants.find(p=>p.player_id===view.me.player_id) ?? view.me}/><strong>¡Atención a la tele!</strong></div>}
      {match.sequential && match.phase === 'voting' && match.duels.map(duel => <Ballot key={duel.duel_id} duel={duel}
        open={open} client={client} onRefresh={onRefresh} sequential phase={match.phase} />)}
      {!match.sequential && match.phase === 'voting' && (match.duels.length
        ? match.duels.map(duel => <Ballot key={duel.duel_id} duel={duel} open={open} client={client} onRefresh={onRefresh} />)
        : <p>En esta tanda no tienes duelos que votar.</p>)}
      {match.phase === 'reveal' && match.duels.map(duel => <Duel key={duel.duel_id} duel={duel} phase={match.phase} participants={view.participants} mobile />)}
      {match.phase === 'finished' && view.podium?.required && view.podium.phase !== 'resolved'
        ? <PlayerPodiumTiePanel view={view} client={client} onRefresh={onRefresh} />
        : match.phase === 'finished'
          ? <PlayerPostgamePanel view={view} client={client} onRefresh={onRefresh} />
          : null}
      {match.ranking && !(match.phase === 'finished' && view.podium?.required && view.podium.phase !== 'resolved') &&
        <Scoreboard ranking={match.ranking} participants={view.participants}
          final={match.phase === 'finished'} me={view.me.player_id} />}
      {match.ranking && view.championship?.available && <section className="championship-standings" aria-label="Clasificación del campeonato">
        <h2>Campeonato · Partida {view.championship.game_number}</h2>
        <Scoreboard ranking={view.championship.ranking} participants={view.participants} me={view.me.player_id} />
      </section>}
    </div>
  </div>;
}
