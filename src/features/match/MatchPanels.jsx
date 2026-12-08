import { useEffect, useRef, useState } from 'react';
import { matchHostControl, matchRemaining, matchSubmit } from './matchSession.js';
import { TvGame } from '../../ui/tv/TvGame.jsx';
import { MobileStage } from '../../ui/stage/Stage.jsx';
import { GameTimer } from '../../ui/components/GameTimer.jsx';
import { EndScreen, MyResultScreen, VoteScreen, WaitScreen, WriteScreen } from '../../ui/mobile/Screens.jsx';
import { PlayerPostgamePanel } from './PostgamePanels.jsx';
import { PlayerPodiumTiePanel } from './PodiumTiePanels.jsx';
import styles from '../../ui/mobile/mobile.module.css';

const titles = {
  question: 'El duelo', option_a: 'El duelo', option_b: 'El duelo',
  answering: 'Tiempo de respuestas', voting: 'Votación abierta', reveal: 'El veredicto',
  round_result: 'Clasificación de la ronda', finished: 'Podio final',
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

export function HostMatchPanel({ view, disabled, lights, onAction, motion }) {
  const { match, game } = view;
  const remaining = useMatchClock(view);
  const control = matchHostControl(view, remaining);
  const autoAdvance = control === 'advance' && (remaining === 0 ||
    (match.phase === 'voting' && match.all_voted) ||
    (match.phase === 'answering' && match.all_answered) || remaining === null || match.phase === 'round_result' || match.phase === 'reveal');
  const actions = useRef(onAction);
  useEffect(() => { actions.current = onAction; }, [onAction]);

  useEffect(() => {
    if (!autoAdvance || disabled || lights) return;
    const timeout = setInterval(() => void actions.current('advance', game), match.phase === 'round_result' ? 10000 : match.phase === 'reveal' ? 7000 : match.phase === 'question' ? 2000 : 1200);
    return () => clearInterval(timeout);
  }, [autoAdvance, disabled, lights, game.id, game.phase_version, match.phase]);

  const nextRound = match.phase === 'round_result' && game.round_number < 3;
  const label = control === 'resume' ? 'Reanudar' : control === 'pause' ? 'Pausar'
    : nextRound ? 'Lanzar siguiente ronda' : match.phase === 'round_result' ? 'Mostrar podio' : 'Avanzar';
  return <TvGame {...{view, remaining, control, label, disabled, lights, motion, onAction}} />;
}

function AnswerForm({ question, open, onRefresh, client, paused, player }) {
  const count = question.lines_required ?? 1;
  const [drafts, setDrafts] = useState(() => Array(count).fill(''));
  const entry = useSubmission(client, question.duel_id, 'answer', onRefresh);
  if (question.submitted || entry.accepted) return <WaitScreen player={player} title="¡Respuesta enviada!" detail="Esperando al resto…" />;
  const trimmed = drafts.map(draft => draft.trim());
  const ready = open && !entry.busy && trimmed.every(Boolean);
  return <WriteScreen question={question.question} drafts={drafts} open={open} paused={paused}
    ready={ready} busy={entry.busy} error={entry.error}
    onDraft={(index, value) => setDrafts(previous => previous.map((draft, i) => i === index ? value : draft))}
    onSubmit={event => {
      event.preventDefault();
      if (ready) void entry.send(count === 3 ? JSON.stringify(trimmed) : trimmed[0]);
    }} />;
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


function Ballot({ duel, phase, open, client, onRefresh, player }) {
  const entry = useSubmission(client, duel.duel_id, 'vote', onRefresh);
  return <VoteScreen duel={duel} phase={phase} open={open} player={player}
    busy={entry.busy} vote={duel.my_vote ?? entry.accepted} error={entry.error} onVote={entry.send} />;
}

export function PlayerMatchPanel({ view, client, onRefresh, headingRef, syncError }) {
  const { match, game } = view;
  const remaining = useMatchClock(view);
  const open = !match.paused && remaining > 0;
  const ending = match.phase === 'finished';
  const tie = ending && view.podium?.required && view.podium.phase !== 'resolved';
  const player = view.participants.find(p => p.player_id === view.me.player_id) ?? view.me;
  const duel = ['question', 'option_a', 'option_b', 'voting', 'reveal'].includes(match.phase);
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


  const result = match.ranking && !tie && <MyResultScreen ranking={match.ranking} participants={view.participants}
    playerId={view.me.player_id} final={ending} />;
  return <MobileStage stageRef={viewportRef}>
    <header className={styles.header}>
      <div><span>Ronda {game.round_number}/3</span>
        <h1 id="player-game-title" ref={headingRef} tabIndex={-1}>{titles[match.phase] ?? 'Respóndelo'}</h1>
      </div>
      {!['question', 'option_a', 'option_b'].includes(match.phase) && <GameTimer remaining={remaining} paused={match.paused} />}
    </header>
    {syncError && <p role="status">{syncError.message}</p>}
    <div key={duel ? `${game.id}/duel/${match.duels?.[0]?.duel_id ?? match.step}` : `${game.id}/${game.round_number}/${match.phase}/${match.step}`}>
      {match.phase === 'answering' && (match.my_question
        ? <AnswerForm key={match.my_question.duel_id} question={match.my_question} open={open}
          client={client} onRefresh={onRefresh} paused={match.paused} player={player} />
        : <WaitScreen player={player} detail="Descansas en esta ventana." />)}
      {duel && (match.duels?.length
        ? match.duels.map(entry => <Ballot key={entry.duel_id} duel={entry} phase={match.phase} open={open}
          client={client} onRefresh={onRefresh} player={player} />)
        : <WaitScreen player={player} />)}
      {!duel && !['answering', 'round_result', 'finished'].includes(match.phase) && <WaitScreen player={player} />}
      {tie ? <PlayerPodiumTiePanel view={view} client={client} onRefresh={onRefresh} />
        : ending ? <EndScreen>{result}<PlayerPostgamePanel view={view} client={client} onRefresh={onRefresh} /></EndScreen>
          : result}
      {match.ranking && view.championship?.available && <section aria-label="Clasificación del campeonato">
        <h2>Campeonato · Partida {view.championship.game_number}</h2>
        <MyResultScreen ranking={view.championship.ranking} participants={view.participants} playerId={view.me.player_id} />
      </section>}
    </div>
  </MobileStage>;
}
