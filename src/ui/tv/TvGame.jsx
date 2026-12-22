import { useEffect, useRef, useState } from 'react';
import { GameBackground, useReducedMotion } from '../components/GameBackground.jsx';
import { GameTransition } from '../components/GameTransition.jsx';
import { GameTimer } from '../components/GameTimer.jsx';
import { DuelScene, IntroScene, PodiumScene, ScoreboardScene, WritingScene } from './Scenes.jsx';
import { scoresQuip, useQuip, useSpotlight } from '../../features/presenter/quips.js';
import styles from './tv.module.css';

const duelPhases = ['question', 'option_a', 'option_b', 'voting', 'reveal'];

function sceneOf(view) {
  const { phase, duels } = view.match;
  if (duelPhases.includes(phase)) return { name: 'duel', key: duels?.[0]?.duel_id ?? 'duel' };
  const name = { answering: 'writing', round_result: 'scores', finished: 'podium' }[phase] ?? 'intro';
  return { name, key: name + view.game.round_number };
}

export function TvGame({ view, remaining, control, label, disabled, lights, motion = true, onAction, podiumActions, podiumRanking, onBackToPodium }) {
  const desired = sceneOf(view);
  const reduced = useReducedMotion() || !motion;
  const [shown, setShown] = useState({ ...desired, view });
  const [transition, setTransition] = useState(() => lights > 0 && !reduced ? { name: 'intro', key: 'initial' } : null);
  const lastDisplayed = useRef(view);
  const latest = useRef(view);
  latest.current = view;
  if (shown.key === desired.key) lastDisplayed.current = view;
  useEffect(() => {
    if (reduced) {
      setTransition(null);
      setShown({ ...desired, view });
    } else if (shown.key !== desired.key && !transition) {
      if (desired.name === 'writing') setShown({ ...desired, view });
      else {
        setShown(prior => ({ ...prior, view: lastDisplayed.current }));
        setTransition(desired);
      }
    }
  }, [desired.key, desired.name, reduced, shown.key, transition, view]);
  const active = shown.key === desired.key || reduced ? view : shown.view;
  const name = reduced ? desired.name : shown.name;
  const match = active.match;
  // Pullitas del presentador al revelar un duelo y en la clasificación de cada ronda.
  const quipDuel = view.match.phase === 'reveal' && view.match.duels?.length === 1 ? view.match.duels[0] : null;
  const quipVotes = quipDuel ? quipDuel.options.reduce((sum, option) => sum + (option.votes ?? 0), 0) : 0;
  const quipWinner = quipDuel?.options.find(option => option.option === quipDuel.winner);
  const duelQuip = !quipDuel ? null : quipDuel.outcome === 'no_votes' ? 'sin_votos' : quipDuel.outcome === 'tie' ? 'empate'
    : quipWinner?.is_house ? 'gana_casa' : quipDuel.outcome === 'winner' && quipVotes >= 2 && quipWinner?.votes === quipVotes ? 'unanime' : null;
  useQuip(duelQuip && quipDuel.duel_id + '/reveal', duelQuip, 900);
  const spotAuthor = duelQuip === 'unanime' ? (view.participants ?? []).find(p => p.player_id === quipWinner?.author_id)
    ?? (view.participants ?? []).find(p => p.display_name === quipWinner?.author_name) : null;
  useSpotlight(spotAuthor && quipDuel.duel_id + '/spot', spotAuthor, '¡Por unanimidad!', 2600);
  const roundScores = view.match.phase === 'round_result' && view.match.ranking ? scoresQuip(view.match.ranking, view.game.id + view.game.round_number) : null;
  useQuip(roundScores && view.game.id + '/' + view.game.round_number + '/scores', roundScores, 1500);
  const background = lights > 0 ? 'intro' : name;
  return <section className={styles.game}>
    <GameBackground scene={background} motion={motion} />
    <div className={styles.scrim} />
    {lights > 0 ? <IntroScene lit={lights} /> : <>
      <header className={styles.header}>
        <span>Ronda {active.game.round_number}/3</span>
        {shown.key === desired.key && !['question', 'option_a', 'option_b'].includes(match.phase) &&
          <GameTimer remaining={remaining} paused={match.paused} sfx={['answering', 'voting'].includes(match.phase)} />}
      </header>
      <div className={styles.scene}>
        {name === 'duel' && <div className={styles.duels} data-batch={(match.duels?.length ?? 0) > 1}>
          {match.duels?.map(duel => <DuelScene key={duel.duel_id} duel={duel} phase={match.phase} participants={active.participants} />)}
        </div>}
        {name === 'writing' && <WritingScene participants={active.participants} activity={match.writing?.activity} progress={match.progress} />}
        {name === 'scores' && <ScoreboardScene ranking={match.ranking} participants={active.participants} />}
        {name === 'podium' && (podiumRanking
          ? <><ScoreboardScene ranking={podiumRanking} participants={active.participants} title="Campeonato de Respóndelo" />
            <button type="button" className={styles.backToPodium} onClick={onBackToPodium}>Volver al podio</button></>
          : <PodiumScene ranking={match.ranking} participants={active.participants}>{podiumActions}</PodiumScene>)}
        {name === 'intro' && <IntroScene />}
      </div>
      {active.championship?.available && match.ranking && <details className={styles.championship}>
        <summary>Campeonato · Partida {active.championship.game_number}</summary>
        <ScoreboardScene ranking={active.championship.ranking} participants={active.participants} title="Campeonato" />
      </details>}
      {control && <footer className={styles.controls}>
        <button disabled={disabled} onClick={() => onAction(control, view.game)}>{label}</button>
        {control === 'pause' && <button disabled={disabled} onClick={() => onAction('advance', view.game)}>Avanzar</button>}
      </footer>}
    </>}
    {transition && <GameTransition key={transition.key} scene={transition.name}
      onCovered={() => setShown({ ...sceneOf(latest.current), view: latest.current })}
      onDone={() => setTransition(null)} />}
  </section>;
}
