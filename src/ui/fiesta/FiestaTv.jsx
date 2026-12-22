import { useEffect, useRef, useState } from 'react';
import { AnswerCard, WinnerEffects } from '../components/AnswerCard.jsx';
import { AutoFitText } from '../components/AutoFitText.jsx';
import { CharacterPortrait, PlayerPortrait } from '../components/CharacterPortrait.jsx';
import { GameBackground } from '../components/GameBackground.jsx';
import { GameTimer } from '../components/GameTimer.jsx';
import { GameIntro } from '../intro/GameIntro.jsx';
import { BigCountdown, COUNTDOWN_MS } from '../stagefx/StageFx.jsx';
// «Cómo se juega» dura 18,5 s en el servidor: el 3, 2, 1 ocupa sus últimos segundos.
export const HOWTO_COUNTDOWN_AT = 18500 - COUNTDOWN_MS;
import { PodiumActions } from '../components/PodiumActions.jsx';
import { FramedDrawing } from '../dibujalo/DrawStage.jsx';
import { asset } from '../adapters/media.js';
import { AWARD_INTRO, AWARD_SECONDS, PODIUM_CUES, PARADE_SECONDS, PARADE_INTRO } from '../../features/fiesta/presenter.js';
import { candidateStars } from '../../features/fiesta/finalRules.js';
import { HOWTO, countdownLabel } from '../../features/fiesta/howto.js';
import { VOICE_TEXT } from '../../features/fiesta/voiceText.js';
import { BallBoard, SLOT_STYLE } from './BallBoard.jsx';
import styles from './fiesta.module.css';
import sceneStyles from '../tv/scenes.module.css';

export const MODE_LABEL = { respondelo: 'Respóndelo', adivinalo: 'Adivínalo', mentiroso: 'Mentiroso', dibujalo: 'Dibújalo' };
export const CATEGORY = {
  respuesta: { title: 'La respuesta de la noche', icon: 'categoria_respuesta' },
  dibujo: { title: 'El dibujo de la noche', icon: 'categoria_dibujo' },
  mentira: { title: 'La mentira de la noche', icon: 'premio_engano' },
  patinazo: { title: 'El patinazo de la noche', icon: 'categoria_patinazo' },
};
export const AWARDS = {
  picasso: { title: 'Picasso de la noche', detail: value => `${value} ${value == 1 ? 'voto' : 'votos'} para sus dibujos` },
  engano: { title: 'Rey o reina del engaño', detail: value => `${value} ${value == 1 ? 'persona cayó' : 'personas cayeron'} en sus mentiras` },
  cerebrito: { title: 'Cerebrito', detail: value => `${new Intl.NumberFormat('es-ES').format(value)} puntos en Adivínalo` },
  payaso: { title: 'Payaso oficial', detail: value => `${value} ${value == 1 ? 'voto' : 'votos'} en Respóndelo` },
  remontada: { title: 'Remontada del año', detail: value => `Subió ${value} ${value == 1 ? 'puesto' : 'puestos'}` },
  alma: { title: 'El alma de la fiesta', detail: value => `${value} envíos en toda la partida` },
};

const fiestaAsset = name => asset('fiesta', name + '.png');

export function Star({ small, className }) {
  return <img className={[styles.star, className].filter(Boolean).join(' ')} data-small={small}
    src={fiestaAsset(small ? 'estrella_pequena' : 'estrella')} alt="" />;
}

function Logo({ size = 'big' }) {
  const [missing, setMissing] = useState(false);
  return missing ? <h1 className={styles.logoText} data-size={size}>La Gran Fiesta</h1>
    : <img className={styles.logo} data-size={size} src={fiestaAsset('logo_gran_fiesta')} alt="La Gran Fiesta"
      onError={() => setMissing(true)} />;
}

function Stars({ value }) {
  return <span className={styles.stars}><Star small /> {value}</span>;
}

function Welcome({ view }) {
  const players = [...(view.players ?? [])].sort((a, b) => a.seat - b.seat);
  const size = players.length > 10 ? 90 : players.length > 6 ? 120 : 150;
  return <section className={styles.center}>
    <Logo />
    <p className={styles.tagline}>{view.series_no > 1 ? `Campeonato de Fiestas · Fiesta ${view.series_no}`
      : 'Cuatro juegos, una bola caprichosa y un solo campeón'}</p>
    {/* Los concursantes entran saltando, uno detrás de otro. */}
    <ul className={styles.welcomeCast}>{players.map((player, index) =>
      <li key={player.player_id} style={{ '--delay': 1.2 + index * 0.25 + 's' }}><PlayerPortrait player={player} size={size} /></li>)}</ul>
  </section>;
}

// Cuenta atrás en vídeo (7 s): «Adria Game presenta…», 4, 3, 2, 1 con un juego cada número y el logo con «¡A jugar!».
// El vídeo lleva su propio sonido (golpes, subida y «¡Que empiece La Gran Fiesta!»). Si el navegador no deja
// reproducirlo con sonido, se ve sin él y la tele pone los efectos. Si el vídeo falla, queda la cuenta atrás en texto.
const COUNTDOWN_CUES = [[0.9, 'fiestaPeg'], [1.65, 'fiestaPeg'], [2.4, 'fiestaPeg'], [3.15, 'fiestaPeg'], [3.9, 'reveal']];
function Countdown({ view, elapsed, cue }) {
  const video = useRef(null);
  const [failed, setFailed] = useState(false);
  const [silent, setSilent] = useState(false);
  useEffect(() => {
    const node = video.current;
    if (!node) return;
    // Si la tele se recarga a mitad, el vídeo sigue por donde va la fase.
    if (Math.abs(node.currentTime - elapsed / 1000) > 0.6) node.currentTime = Math.min(elapsed / 1000, 6.9);
    node.muted = false;
    node.play().catch(() => { node.muted = true; setSilent(true); node.play().catch(() => setFailed(true)); });
  }, [elapsed > 0]); // eslint-disable-line react-hooks/exhaustive-deps
  const due = failed || silent ? COUNTDOWN_CUES.filter(([at]) => elapsed >= at * 1000 && elapsed < at * 1000 + 1500) : [];
  useEffect(() => { for (const [at, sound] of due) cue(view.id + ':' + view.version + ':count:' + at, sound); },
    [due.map(([at]) => at).join(), view.id, view.version, cue]); // eslint-disable-line react-hooks/exhaustive-deps
  if (failed) return <section className={styles.center}>
    <p className={styles.eyebrow}>La Gran Fiesta empieza en…</p>
    <strong className={styles.countdown} key={countdownLabel(elapsed)} data-go={countdownLabel(elapsed).length > 1}>{countdownLabel(elapsed)}</strong>
  </section>;
  return <video ref={video} className={styles.opening} src={asset('fiesta', 'cuenta_atras_fiesta.mp4')} playsInline preload="auto"
    onError={() => setFailed(true)} />;
}

// Cómo se juega el minijuego que ha elegido La Bola, antes de empezarlo.
function Howto({ view }) {
  const mode = view.stage?.mode;
  return <section className={`${styles.rules} ${styles.howto}`} style={{ '--mode': SLOT_STYLE[mode]?.color }}>
    <h2><img className={styles.howtoIcon} src={fiestaAsset('icono_' + mode)} alt="" />Cómo se juega a {MODE_LABEL[mode]}</h2>
    <div className={styles.ruleCards}>{(HOWTO[mode] ?? []).map((step, index) =>
      <article key={step.title} style={{ '--delay': index * 1.2 + 's' }}>
        <span className={styles.stepNumber}>{index + 1}</span>
        <span className={styles.where}>En {step.where === 'tele' ? 'la tele' : 'tu móvil'}</span>
        <h3>{step.title}</h3>
        <p>{step.text}</p>
      </article>)}</div>
    {view.stage?.doubled && <p className={styles.tagline}>¡Este juego vale el doble de estrellas!</p>}
  </section>;
}

function Parade({ view, elapsed }) {
  const players = [...view.players].sort((a, b) => a.seat - b.seat);
  const current = Math.min(players.length - 1, Math.floor(Math.max(0, elapsed - PARADE_INTRO * 1000) / (PARADE_SECONDS * 1000)));
  const star = players[current];
  return <section className={styles.parade}>
    <h2>Los concursantes de esta noche</h2>
    <div className={styles.spotlight} key={star?.player_id}>
      <CharacterPortrait characterId={star?.character_id} size={420} />
      <strong>{star?.display_name}</strong>
    </div>
    <ol className={styles.lineup}>{players.map((player, index) => <li key={player.player_id} data-state={
      index < current ? 'done' : index === current ? 'now' : 'next'}>
      <CharacterPortrait characterId={player.character_id} size={96} />
    </li>)}</ol>
  </section>;
}

function Rules() {
  return <section className={styles.rules}>
    <h2>Las reglas, rápido</h2>
    <div className={styles.ruleCards}>
      <article style={{ '--delay': '0s' }}>
        <h3>Cuatro juegos</h3>
        <div className={styles.modeIcons}>{['respondelo', 'adivinalo', 'mentiroso', 'dibujalo'].map(mode =>
          <img key={mode} src={fiestaAsset('icono_' + mode)} alt={MODE_LABEL[mode]} />)}</div>
        <p>Una vez cada uno. La Bola elige el orden y Respóndelo cierra la noche.</p>
      </article>
      <article style={{ '--delay': '.5s' }}>
        <h3>Estrellas</h3>
        <ol className={styles.scale}>{[10, 8, 6, 5, 4, 3, 2, 1].map((value, index) =>
          <li key={value}><span>{index + 1}.º</span><Stars value={value} /></li>)}</ol>
      </article>
      <article style={{ '--delay': '1s' }}>
        <h3>La gran final</h3>
        <div className={styles.modeIcons}>{['respuesta', 'dibujo', 'mentira', 'patinazo'].map(key => CATEGORY[key]).map(category =>
          <img key={category.icon} src={fiestaAsset(category.icon)} alt="" />)}</div>
        <p>El público vota los mejores momentos: 3, 2 y 1 estrellas.</p>
      </article>
    </div>
  </section>;
}

function Ball({ view, elapsed, remaining, cue }) {
  const dropper = view.players.find(player => player.player_id === view.ball?.dropper);
  const mode = view.stage?.mode ?? view.ball?.target;
  const surprise = view.phase === 'surprise' ? view.ball?.target : null;
  return <section className={styles.ballScene}>
    <div className={styles.boardSlot}>
      <BallBoard phase={view.phase} ball={view.ball} elapsedMs={elapsed}
        onPeg={id => cue(view.id + ':' + view.version + ':peg:' + id, 'fiestaPeg')}
        onLand={() => cue(view.id + ':' + view.version + ':land', 'fiestaLand')} />
    </div>
    <aside className={styles.ballInfo}>
      <p className={styles.eyebrow}>Minijuego {view.stage_no} de 4</p>
      {view.phase === 'ball' && <>
        <h2>¡Es la hora de La Bola!</h2>
        <PlayerPortrait player={dropper} size={200} />
        <p>{view.stage_no === 1 ? 'Le toca soltarla a' : 'Va último y suelta la bola'}: <strong>{dropper?.display_name}</strong></p>
        <p className={styles.hint}>Pulsa «¡Suelta la bola!» en tu móvil</p>
        <GameTimer remaining={remaining} paused={view.paused} sfx />
      </>}
      {view.phase === 'drop' && <>
        <h2>¡Allá va!</h2>
        <PlayerPortrait player={dropper} size={170} />
        <p>La bola decide el {['primer', 'segundo', 'tercer', 'último'][view.stage_no - 1] ?? 'siguiente'} juego</p>
      </>}
      {surprise && <div className={styles.surprise} data-kind={surprise}>
        <img src={fiestaAsset('rotulo_' + surprise)} alt="" />
        <h2>{surprise === 'doble' ? '¡Doble o nada!' : '¡Rebote!'}</h2>
        <p>{surprise === 'doble' ? 'El próximo juego vale el doble de estrellas.' : 'La bola quiere hacerse la interesante.'}</p>
      </div>}
      {view.phase === 'announce' && mode && <div className={styles.announce} style={{ '--mode': SLOT_STYLE[mode].color }}>
        <img src={fiestaAsset('icono_' + mode)} alt="" />
        <h2>{MODE_LABEL[mode]}</h2>
        {view.stage?.doubled && <p className={styles.double}>¡Vale doble!</p>}
      </div>}
    </aside>
  </section>;
}

function Standings({ view, elapsed, cue }) {
  const table = elapsed > 7000;
  // Con más de 8 jugadores la tabla se reparte en dos columnas para que quepa entera.
  const wide = view.players.length > 8;
  const stage = view.stages.find(item => item.stage_no === view.stage_no);
  const byGain = [...view.players].sort((a, b) => (a.gained_position ?? 99) - (b.gained_position ?? 99) || a.seat - b.seat);
  useEffect(() => { cue(view.id + ':' + view.version + ':stars', 'fiestaStar'); }, [view.id, view.version, cue]);
  return <section className={styles.standings}>
    <h2>{table ? 'Clasificación de la Fiesta' : `Estrellas de ${MODE_LABEL[stage?.mode] ?? 'este juego'}`}
      {stage?.doubled && !table && <span className={styles.double}> · ¡Doble!</span>}</h2>
    {stage?.skipped && !table && <p className={styles.hint}>Este juego no se pudo jugar: no reparte estrellas.</p>}
    {!table ? <ol className={styles.gains}>{byGain.map((player, index) => <li key={player.player_id}
      style={{ '--delay': index * 0.35 + 's' }}>
      <span className={styles.place}>{player.gained_position ? player.gained_position + '.º' : '—'}</span>
      <PlayerPortrait player={player} size={view.players.length > 8 ? 110 : view.players.length > 5 ? 150 : 200} />
      <strong className={styles.coin}>+{player.gained}<Star small /></strong>
    </li>)}</ol>
    : <ol className={styles.table} data-wide={wide} style={{ '--rows': Math.ceil(view.players.length / 2) }}>{view.players.map((player, index) => {
      const move = view.stage_no > 1 ? player.previous_rank - player.rank : 0;
      return <li key={player.player_id} style={{ '--from': (wide ? 0 : move * 100) + '%', '--delay': index * 0.08 + 's' }}>
        <span className={styles.place}>{player.rank}.º</span>
        <CharacterPortrait characterId={player.character_id} size={wide ? 60 : 78} />
        <span className={styles.name}>{player.display_name}</span>
        <span className={styles.move} data-move={move > 0 ? 'up' : move < 0 ? 'down' : 'same'}>
          {move > 0 ? '▲' : move < 0 ? '▼' : ''}</span>
        <Stars value={player.stars} />
      </li>;
    })}</ol>}
  </section>;
}

function Candidate({ candidate, category, shown, players, crowned, stars }) {
  const author = players.find(player => player.player_id === candidate.author_id);
  const payload = candidate.payload;
  return <article className={styles.candidate} data-category={category} data-crowned={crowned}>
    {crowned && <WinnerEffects />}
    {category === 'respuesta' && <>
      <div className={styles.prompt}><AutoFitText text={payload.prompt} min={20} max={30} maxLines={3} /></div>
      <AnswerCard variant="nube" side={candidate.number % 2 ? 'A' : 'B'} revealed
        text={payload.lines?.length ? payload.lines : payload.text} winner={crowned} />
    </>}
    {category === 'dibujo' && <>
      <div className={styles.frame}><FramedDrawing strokes={payload.drawing} replay duration={3000} delay={(candidate.number - 1) * 700} /></div>
      <p className={styles.phrase}>«{payload.phrase}»</p>
    </>}
    {category === 'mentira' && <>
      <div className={styles.prompt}><AutoFitText text={payload.prompt} min={20} max={30} maxLines={3} /></div>
      <p className={styles.wrong}>{payload.lie}</p>
      <p className={styles.correct}>Verdad: {payload.truth} · Engañó a {payload.fooled}</p>
    </>}
    {category === 'patinazo' && <>
      <div className={styles.prompt}><AutoFitText text={payload.prompt} min={20} max={30} maxLines={3} /></div>
      <p className={styles.wrong}>{payload.wrong}</p>
      <p className={styles.correct}>Correcta: {payload.correct}</p>
    </>}
    {shown && <footer>
      <PlayerPortrait player={author} size={84} />
      <strong>{candidate.votes} {candidate.votes === 1 ? 'voto' : 'votos'}</strong>
      {stars > 0 && <strong className={styles.coin}>+{stars}<Star small /></strong>}
      {candidate.voters?.length > 0 && <span className={styles.voterRow} aria-label="Le han votado">
        {candidate.voters.map(id => players.find(player => player.player_id === id)).filter(Boolean)
          .map(player => <PlayerPortrait key={player.player_id} player={{ ...player, display_name: '' }} size={64} />)}
      </span>}
    </footer>}
  </article>;
}

function Final({ view, elapsed, remaining }) {
  const final = view.final;
  if (view.phase === 'final_intro') return <section className={styles.center}>
    <p className={styles.eyebrow}>¡Llega la gran final!</p>
    <h1 className={styles.title}>El Veredicto del público</h1>
    <div className={styles.categoryRow}>{final.categories.map((key, index) => <div key={key} style={{ '--delay': index * 0.6 + 's' }}>
      <img src={fiestaAsset(CATEGORY[key].icon)} alt="" /><span>{CATEGORY[key].title}</span></div>)}</div>
    <p className={styles.tagline}>Votáis desde el móvil · 3, 2 y 1 estrellas</p>
  </section>;
  const category = CATEGORY[final.category];
  const shown = view.phase === 'final_reveal';
  const top = shown ? Math.max(0, ...final.candidates.map(candidate => candidate.votes)) : 0;
  const earned = shown ? candidateStars(final.candidates) : new Map();
  const visible = view.phase === 'final_show' ? Math.min(final.candidates.length, 1 + Math.floor(Math.max(0, elapsed - 2500) / 3500)) : final.candidates.length;
  return <section className={styles.final}>
    <header>
      <img src={fiestaAsset(category.icon)} alt="" />
      <div><p className={styles.eyebrow}>Categoría {final.index + 1} de {final.categories.length}</p><h2>{category.title}</h2></div>
      {view.phase === 'final_vote' && <div className={styles.voteStatus}>
        <span>¡A votar en el móvil!</span><GameTimer remaining={remaining} paused={view.paused} sfx />
      </div>}
    </header>
    <div className={styles.candidates} data-count={final.candidates.length}>
      {final.candidates.slice(0, visible).map(candidate => <Candidate key={candidate.id} candidate={candidate}
        category={final.category} shown={shown} players={view.players} stars={earned.get(candidate.id)}
        crowned={shown && top > 0 && candidate.votes === top} />)}
    </div>
  </section>;
}

function Podium({ view, elapsed, cue }) {
  const reveal = elapsed > PODIUM_CUES.first * 1000 ? 1 : elapsed > PODIUM_CUES.second * 1000 ? 2 : elapsed > PODIUM_CUES.third * 1000 ? 3 : 4;
  useEffect(() => { if (reveal < 4) cue(view.id + ':podium:' + reveal, reveal === 1 ? 'fiestaFanfare' : 'fiestaDrumroll'); }, [reveal, view.id, cue]);
  const top = [2, 1, 3].flatMap(rank => view.players.filter(player => player.rank === rank));
  return <section className={[sceneStyles.podium, styles.podium].join(' ')}>
    <Logo size="small" />
    <ol>{top.map(player => <li key={player.player_id} data-rank={player.rank} data-hidden={player.rank < reveal}>
      <div className={sceneStyles.winner}>
        {player.rank === 1 && reveal === 1 && <WinnerEffects />}
        <PlayerPortrait player={player} size={player.rank === 1 ? 230 : 182} mood={player.rank === 1 && reveal === 1 ? 'dance' : undefined} />
      </div>
      <Stars value={player.stars} />
      <div className={sceneStyles.step}>{player.rank}.º</div>
    </li>)}</ol>
  </section>;
}

function Awards({ view, elapsed }) {
  const index = Math.max(0, Math.min(view.awards.length - 1, Math.floor(Math.max(0, elapsed - AWARD_INTRO * 1000) / (AWARD_SECONDS * 1000))));
  const award = view.awards[index];
  if (elapsed < AWARD_INTRO * 1000 || !award) return <section className={styles.center}>
    <p className={styles.eyebrow}>Y ahora…</p><h1 className={styles.title}>Los premios honoríficos</h1>
  </section>;
  const winners = award.players.map(id => view.players.find(player => player.player_id === id)).filter(Boolean);
  return <section className={styles.awards}>
    <p className={styles.eyebrow}>Premio {index + 1} de {view.awards.length}</p>
    <article className={styles.awardCard} key={award.award}>
      <img src={fiestaAsset('premio_' + award.award)} alt="" />
      <h2>{AWARDS[award.award].title}</h2>
      <div className={styles.awardWinners}>{winners.map(player => <PlayerPortrait key={player.player_id} player={player} size={200} mood="win" delay={.5} />)}</div>
      <p>{AWARDS[award.award].detail(Number(award.value))}</p>
    </article>
  </section>;
}

function Finished({ view, busy, actions }) {
  const championship = view.series_no > 1;
  const rows = championship ? [...view.players].sort((a, b) => b.series_stars - a.series_stars) : view.players;
  return <section className={styles.finished}>
    <Logo size="small" />
    <h2>{championship ? `Campeonato de Fiestas · tras ${view.series_no} Fiestas` : 'Clasificación final'}</h2>
    <ol className={styles.table} data-compact={rows.length > 6} data-wide={rows.length > 10}
      style={{ '--rows': Math.ceil(rows.length / 2) }}>{rows.map(player => <li key={player.player_id}>
      <span className={styles.place}>{player.rank}.º</span>
      <CharacterPortrait characterId={player.character_id} size={rows.length > 6 ? 52 : 64} />
      <span className={styles.name}>{player.display_name}</span>
      <Stars value={championship ? player.series_stars : player.stars} />
    </li>)}</ol>
    <PodiumActions busy={busy} {...actions} />
  </section>;
}

// La TV de La Gran Fiesta: todo antes, entre y después de los minijuegos.
export function FiestaTv({ fiesta, cue, busy, actions, waitingStars, caption }) {
  const { view, elapsed, remaining, command } = fiesta;
  useEffect(() => {
    // Control manual de respaldo: espacio pausa o reanuda, flecha derecha avanza.
    function key(event) {
      if (event.target instanceof HTMLElement && ['INPUT', 'TEXTAREA', 'BUTTON'].includes(event.target.tagName)) return;
      if (event.code === 'Space') { event.preventDefault(); void command(view.paused ? 'resume' : 'pause'); }
      if (event.code === 'ArrowRight') void command('advance');
    }
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, [command, view.paused]);
  useEffect(() => {
    const sound = { surprise: 'fiestaSurprise', announce: 'reveal', final_reveal: 'reveal', awards: 'podium' }[view.phase];
    if (sound) cue(view.id + ':' + view.version + ':phase', sound);
  }, [view.id, view.version, view.phase, cue]);
  const phase = view.phase;
  const scene = ['countdown', 'ball', 'drop', 'surprise', 'announce', 'howto', 'welcome', 'final_intro'].includes(phase) ? 'fiesta'
    : phase === 'standings' ? 'scores' : phase.startsWith('final') ? 'voting' : ['podium', 'awards', 'finished'].includes(phase) ? 'podium' : 'intro';
  // Las fases con presentador reservan abajo la franja de los subtítulos, para que no tapen nada ni muevan la pantalla.
  // En La Bola no salen: el tablero ocupa toda la altura y el panel de la derecha ya cuenta lo que pasa.
  const reserve = !['countdown', 'rules', 'howto', 'ball', 'drop', 'surprise', 'announce', 'playing', 'finished'].includes(phase) && !waitingStars;
  const captioned = Boolean(reserve && caption && VOICE_TEXT[caption]);
  return <div className={styles.tv} data-phase={phase} data-caption={reserve}>
    <GameBackground scene={scene} />
    {phase === 'countdown' && <Countdown view={view} elapsed={elapsed} cue={cue} />}
    {phase === 'welcome' && <Welcome view={view} />}
    {phase === 'howto' && <Howto view={view} />}
    {phase === 'howto' && <BigCountdown ms={elapsed - HOWTO_COUNTDOWN_AT} />}
    {phase === 'parade' && <Parade view={view} elapsed={elapsed} />}
    {phase === 'rules' && <Rules />}
    {['ball', 'drop', 'surprise', 'announce'].includes(phase) && <Ball view={view} elapsed={elapsed} remaining={remaining} cue={cue} />}
    {/* Cabecera del juego que ha tocado (la voz ya la pone La Bola): entra cuando la bola ya se ha visto caer. */}
    {phase === 'announce' && elapsed > 1400 && <GameIntro mode={view.stage?.mode ?? view.ball?.target} players={view.players}
      voice={false} hold doubled={Boolean(view.stage?.doubled)} />}
    {(phase === 'playing' || waitingStars) && <section className={styles.center}>
      <h1 className={styles.title}>¡Fin del juego!</h1><p className={styles.tagline}>Contando estrellas…</p></section>}
    {phase === 'standings' && <Standings view={view} elapsed={elapsed} cue={cue} />}
    {phase.startsWith('final_') && <Final view={view} elapsed={elapsed} remaining={remaining} />}
    {phase === 'podium' && <Podium view={view} elapsed={elapsed} cue={cue} />}
    {phase === 'awards' && <Awards view={view} elapsed={elapsed} />}
    {phase === 'finished' && <Finished view={view} busy={busy} actions={actions} />}
    {view.paused && <p className={styles.paused} role="status">En pausa · pulsa espacio para seguir</p>}
    {/* Subtítulos del presentador: lo que dice, en un bocadillo abajo (salvo donde la pantalla ya lo cuenta). */}
    {captioned && <p className={styles.caption} key={caption} aria-live="polite">{VOICE_TEXT[caption]}</p>}
  </div>;
}
