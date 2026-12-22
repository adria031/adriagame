import { useEffect, useMemo, useState } from 'react';
import QRCode from 'qrcode';
import { AnswerCard, VsBadge, WinnerEffects } from '../components/AnswerCard.jsx';
import { AutoFitText } from '../components/AutoFitText.jsx';
import { PlayerPortrait } from '../components/CharacterPortrait.jsx';
import { useReducedMotion } from '../components/GameBackground.jsx';
import { PreloadTransitions } from '../components/GameTransition.jsx';
import { podiumStageRows } from '../../features/match/ceremonyRules.js';
import styles from './scenes.module.css';

const number = new Intl.NumberFormat('es-ES');

function QrPanel({ url }) {
  const { size, path } = useMemo(() => {
    const { modules } = QRCode.create(url, { errorCorrectionLevel: 'M' });
    let path = '';
    for (let y = 0; y < modules.size; y++) {
      for (let x = 0; x < modules.size; x++) {
        if (modules.get(y, x)) path += `M${x + 4},${y + 4}h1v1h-1z`;
      }
    }
    return { size: modules.size + 8, path };
  }, [url]);
  return <section className={styles.qr} aria-label="Entrada móvil">
    <a href={url} target="_blank" rel="noreferrer" aria-label="Abrir el acceso de jugadores">
      <svg viewBox={`0 0 ${size} ${size}`} shapeRendering="crispEdges" aria-hidden="true">
        <path fill="white" d={`M0 0H${size}V${size}H0Z`} />
        <path fill="var(--ink)" d={path} />
      </svg>
    </a>
    <h1>Escanea el QR</h1>
  </section>;
}

function ModeButton({ title, note, onClick, disabled, color }) {
  return <button type="button" className={styles.modeButton} data-color={color}
    disabled={disabled} onClick={onClick}>
    <strong>{title}</strong>
    {note && <span>{note}</span>}
  </button>;
}

const GAME_MODES = [
  { id: 'respondelo', title: 'Respóndelo', color: 'pink', minimum: 1, column: 'left' },
  { id: 'adivinalo', title: 'Adivínalo', color: 'yellow', minimum: 2, column: 'right' },
  { id: 'mentiroso', title: 'Mentiroso', color: 'cyan', minimum: 3, column: 'left' },
  { id: 'dibujalo', title: 'Dibújalo', color: 'orange', minimum: 3, column: 'left' },
  { id: 'fiesta', title: 'Fiesta', color: 'mint', minimum: 3, column: 'right' },
];

export function LobbyScene({ players, connected, arrivals, url, disabled, launchers, slow, secretTest }) {
  function modes(column) {
    return GAME_MODES.filter(mode => mode.column === column).map(mode => {
      const launch = launchers?.[mode.id];
      const tooMany = mode.maximum && connected > mode.maximum;
      // Modo test secreto: con un solo jugador, la Fiesta se puede lanzar igual (la tele añade jugadores de prueba).
      const ready = (connected >= mode.minimum && !tooMany) || (secretTest && mode.id === 'fiesta' && connected === 1);
      const note = mode.comingSoon ? 'Próximamente'
        : ready ? 'Jugar' : tooMany ? 'Máximo 8 jugadores' : mode.minimum === 1 ? 'Esperando jugadores' : `Mínimo ${mode.minimum} jugadores`;
      return <ModeButton key={mode.id} title={mode.title} color={mode.color} note={note}
        disabled={disabled || mode.comingSoon || !ready || !launch} onClick={launch} />;
    });
  }

  return <section className={styles.lobby}>
    <PreloadTransitions />
    {slow?.factor > 1 && <p className={styles.slowMode} role="status">
      <strong>Modo abuelo</strong> +50 % de tiempo{slow.players?.length ? ' · ' + slow.players.join(', ') : ''}</p>}
    <div className={styles.modeLayout}>
      <div className={styles.modeColumn}>{modes('left')}</div>
      <QrPanel url={url} />
      <div className={styles.modeColumn}>{modes('right')}</div>
    </div>
    <div className={styles.lobbyPlayers}>
      {players.map(player => <div key={player.id} data-arrival={arrivals.includes(player.id)}>
        <PlayerPortrait player={player} size={120} />
      </div>)}
    </div>
  </section>;
}

export function IntroScene({ lit }) {
  return <section className={styles.intro}>
    <h1>¡A jugar!</h1>
    {lit > 0 && <strong key={lit} role="status">{6 - lit}</strong>}
  </section>;
}

export function WritingScene({ participants, activity = {}, progress }) {
  return <section className={styles.writing}>
    <h1>¡A escribir en el móvil!</h1>
    {progress && <p role="status">{progress.submitted} de {progress.expected} respuestas</p>}
    <div className={styles.writers}>{participants.map(player => <PlayerPortrait key={player.player_id ?? player.id}
      player={player} completed={activity[player.player_id ?? player.id] === 'complete'} live />)}</div>
  </section>;
}

const verdicts = {
  tie: '¡Empate!', forfeit: 'Victoria por incomparecencia', no_answers: 'Sin respuestas', no_votes: 'Sin votos',
};

export function DuelScene({ duel, phase, participants }) {
  const result = phase === 'reveal';
  const total = result ? duel.options.reduce((sum, option) => sum + (option.votes ?? 0), 0) : 0;
  const winner = result && duel.options.find(option => option.option === duel.winner);
  const title = verdicts[duel.outcome] ?? (winner && (total > 0 && winner.votes === total
    ? `¡Victoria unánime de ${winner.author_name}!` : `¡Gana ${winner.author_name}!`));
  return <article className={styles.duel} data-duel={duel.duel_id}>
    <div className={styles.question}><AutoFitText text={duel.question} min={40} max={64} maxLines={2} /></div>
    <div className={styles.duelCards}>
      {['A', 'B'].map(side => {
        const option = duel.options.find(item => item.option === side);
        return <AnswerCard key={side} variant="nube" side={side} revealed={Boolean(option)}
          text={option?.lines?.length ? option.lines : option?.text ?? (option ? 'Sin respuesta' : '')}
          state={winner && winner.option !== side ? 'loser' : 'normal'} winner={winner?.option === side} />;
      })}
      <div className={styles.vsSlot}>{duel.options.length === 2 && !result && <VsBadge />}</div>
    </div>
    <footer className={styles.verdict}>
      {result ? <>
        <strong className={styles.verdictTitle}>{title}</strong>
        <div className={styles.results}>{duel.options.map(option => {
          const author = option.is_house ? null : participants.find(player => player.player_id === option.author_id ||
            player.display_name === option.author_name);
          return <div key={option.option} data-side={option.option} className={styles.credits}>
            <PlayerPortrait player={{ ...author, display_name: option.author_name }} size={66}
              mood={winner && !option.is_house ? (winner.option === option.option ? 'win' : 'lose') : undefined} delay={.4} />
            <strong>{option.votes} {option.votes === 1 ? 'voto' : 'votos'}{!option.is_house && ` · ${number.format(option.points ?? 0)} puntos`}</strong>
            {option.voters?.length > 0 && <span className={styles.voterRow} aria-label="Le han votado">
              {option.voters.map(id => participants.find(player => (player.player_id ?? player.id) === id)).filter(Boolean)
                .map((player, index) => <PlayerPortrait key={player.player_id ?? player.id} player={{ ...player, display_name: '' }} size={52}
                  mood="pop" delay={.3 + index * .18} />)}
            </span>}
          </div>;
        })}</div>
      </> : phase === 'voting' ? <p>Votad desde el móvil</p> : null}
    </footer>
  </article>;
}

function AnimatedPoints({ value }) {
  const reduced = useReducedMotion();
  const [points, setPoints] = useState(value);
  useEffect(() => {
    if (reduced) return;
    let frame;
    const start = performance.now();
    function count(now) {
      const t = Math.min(1, (now - start) / 420);
      setPoints(Math.round(value * (1 - (1 - t) ** 3)));
      if (t < 1) frame = requestAnimationFrame(count);
    }
    frame = requestAnimationFrame(count);
    return () => cancelAnimationFrame(frame);
  }, [value, reduced]);
  return <strong aria-label={number.format(value) + ' puntos'}>{number.format(reduced ? value : points)} pts</strong>;
}

export function ScoreboardScene({ ranking = [], participants = [], title = 'Clasificación' }) {
  const [index, setIndex] = useState(0);
  const profiles = new Map(participants.map(player => [player.player_id, player]));
  const size = 6;
  const pages = Math.max(1, Math.ceil(ranking.length / size));
  const page = Math.min(index, pages - 1);
  return <section className={styles.standings}>
    <h1>{title}</h1>
    <ol>{ranking.slice(page * size, (page + 1) * size).map(row => <li key={row.player_id}>
      <strong>{row.rank}.º</strong>
      <PlayerPortrait player={{ ...profiles.get(row.player_id), ...row, display_name: '' }} size={76} mood={row.rank === 1 ? 'dance' : undefined} />
      <span>{row.display_name ?? profiles.get(row.player_id)?.display_name}</span><AnimatedPoints value={row.points} />
    </li>)}</ol>
    {pages > 1 && <nav aria-label="Páginas de la clasificación">
      <button className={styles.button} disabled={page === 0} onClick={() => setIndex(page - 1)}>Anterior</button>
      <span>Página {page + 1} de {pages}</span>
      <button className={styles.button} disabled={page + 1 === pages} onClick={() => setIndex(page + 1)}>Siguiente</button>
    </nav>}
  </section>;
}

export function PodiumScene({ ranking = [], participants = [], children }) {
  const [full, setFull] = useState(false);
  const profiles = new Map(participants.map(player => [player.player_id, player]));
  const podium = podiumStageRows(ranking.map(row => ({ ...profiles.get(row.player_id), ...row })));
  return <section className={styles.podium}>
    {full ? <ScoreboardScene ranking={ranking} participants={participants} /> : <>
      <h1>Podio final</h1>
      <ol>{podium.map(player => <li key={player.player_id} data-rank={player.rank}>
        <div className={styles.winner}>
          {player.rank === 1 && <WinnerEffects />}
          <PlayerPortrait player={player} size={182} mood={player.rank === 1 ? 'dance' : undefined} />
        </div>
        <strong>{number.format(player.points)} pts</strong>
        <div className={styles.step}>{player.rank}.º</div>
      </li>)}</ol>
    </>}
    <button className={styles.button} onClick={() => setFull(value => !value)}>{full ? 'Volver al podio' : 'Clasificación completa'}</button>
    {children}
  </section>;
}
