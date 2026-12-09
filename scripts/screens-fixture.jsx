import { createRoot } from 'react-dom/client';
import '@fontsource/fredoka/500.css';
import '@fontsource/fredoka/600.css';
import '@fontsource/fredoka/700.css';
import '../src/ui/tokens.css';
import '../src/ui/base.css';
import { MobileStage, TvStage } from '../src/ui/stage/Stage.jsx';
import { GameBackground } from '../src/ui/components/GameBackground.jsx';
import { TvGame } from '../src/ui/tv/TvGame.jsx';
import { LobbyScene } from '../src/ui/tv/Scenes.jsx';
import { HostFinal, MobileFinal } from '../src/ui/components/FinalPanels.jsx';
import { HostTie, MobileTie } from '../src/ui/components/TiePanels.jsx';
import { CharacterPicker, EndScreen, JoinScreen, MyResultScreen, VoteScreen, WaitScreen, WriteScreen } from '../src/ui/mobile/Screens.jsx';
import { GameTimer } from '../src/ui/components/GameTimer.jsx';
import { CHARACTERS_UI } from '../src/ui/adapters/characters.js';
import styles from '../src/ui/mobile/mobile.module.css';

const root = createRoot(document.querySelector('#root'));
const response = {
  palabra: '¡Tostadora!',
  continua: 'a'.repeat(120),
  larga: ('Compré una maleta con patas para que volviera sola del aeropuerto y ahora me pide vacaciones pagadas y un seguro de equipaje. ').repeat(2).slice(0, 140),
};
const question = '¿Qué diría una maleta con patas que ha vuelto sola del aeropuerto y quiere celebrar sus primeras vacaciones sin su dueño?';
const noop = () => {};

window.fixture = ({ screen, phase, sample = 'larga', count = 8, motion = false }) => {
  const people = CHARACTERS_UI.slice(0, count).map((character, i) => ({
    id: String(i), player_id: String(i), character_id: character.serverId,
    display_name: i === 0 ? 'Alejandra Montes' : character.label,
  }));
  const ranking = people.map((p, index) => ({ player_id: p.id, rank: index + 1, display_name: p.display_name, points: 5500 - index * 500 }));
  const letters = phase === 'question' ? [] : phase === 'option_a' ? ['A'] : ['A', 'B'];
  const slots = letters.map((option, i) => ({
    option, text: response[sample], author_name: people[i].display_name, author_id: people[i].id,
    votes: 3 - i, points: i === 0 ? 1000 : 0,
    lines: sample === 'remates' ? Array.from({ length: 3 }, () => response.larga) : undefined,
  }));
  const duel = { duel_id: 'duel', question, options: slots, can_vote: true, outcome: phase === 'reveal' ? 'winner' : null, winner: phase === 'reveal' ? 'A' : null };
  const ballot = { available: true, status: 'open', votes_cast: 2, eligible: count, options: ['rematch', 'championship', 'finish'] };
  const tie = { available: true, phase: 'voting', rank: 1, attempt: 1, contenders: people.slice(0, 2), question,
    options: slots.map(item => ({ ...item, token: item.option })), received: 2, expected: count - 2, can_vote: true };
  const view = { game: { id: 'game', round_number: 1 }, participants: people, match: { phase, duels: [duel], ranking,
    progress: { submitted: 2, expected: count }, writing: { activity: { 0: 'complete', 1: 'complete' } } } };
  const result = <MyResultScreen ranking={ranking} participants={people} playerId="0" final={phase === 'finished'} />;
  if (screen === 'tv') {
    root.render(<TvStage motion={motion}>
      {phase === 'lobby' ? <><GameBackground scene="lobby" motion={motion} />
        <LobbyScene players={people} arrivals={[]} url="https://example.com/play/ADRIA" connected={count} launchers={{ respondelo: noop }} /></>
        : phase === 'tie' ? <HostTie tie={tie} motion={motion} action={noop} />
        : phase === 'postgame' ? <HostFinal ballot={ballot} motion={motion} action={noop} />
        : <TvGame view={view} remaining={phase === 'voting' || phase === 'answering' ? 35000 : null} lights={phase === 'intro' ? 3 : 0}
          control={phase === 'voting' ? 'pause' : null} label="Pausar" motion={motion} onAction={noop} />}
    </TvStage>);
    return;
  }
  root.render(<MobileStage>
    <header className={styles.header}><h1>Respóndelo</h1>{['answering', 'voting'].includes(phase) && <GameTimer remaining={35000} />}</header>
    {phase === 'join' ? <JoinScreen name="Alejandra Montes" onName={noop} onSubmit={event => event.preventDefault()}>
      <CharacterPicker inventory={{ enabled: CHARACTERS_UI.map(character => character.serverId),
        reservations: [{ character_id: 'basilio', display_name: 'Pablo', mine: false }] }} characterId="alba" onCharacter={noop} />
    </JoinScreen> : phase === 'wait' ? <WaitScreen player={people[0]} />
      : phase === 'answering' ? <WriteScreen question={question} drafts={['']} open ready={false} onDraft={noop} />
      : phase === 'round_result' ? result
      : phase === 'finished' ? <EndScreen>{result}<MobileFinal ballot={ballot} vote={noop} /></EndScreen>
      : phase === 'tie' ? <MobileTie tie={tie} submit={noop} />
      : <VoteScreen duel={duel} phase={phase} open onVote={noop} player={people[0]} />}
  </MobileStage>);
};
