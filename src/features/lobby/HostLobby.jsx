import { useEffect, useRef, useState } from 'react';
import { Settings2, Volume2, VolumeX } from 'lucide-react';
import { Link, useParams } from 'react-router-dom';
import { endsRoom, LobbyError, lobbyClient, roomRpc } from '../../lib/supabase/lobby.js';
import { latestGameView, matchCommand } from '../match/matchSession.js';
import { isDuelScene, HostMatchPanel, StartingLights } from '../match/MatchPanels.jsx';
import { HostPostgamePanel } from '../match/PostgamePanels.jsx';
import { stageCue } from './stageDirection.js';
import { HostPodiumTiePanel } from '../match/PodiumTiePanels.jsx';
import { HostAnswerPanel } from '../answers/HostAnswerPanel.jsx';
import { Brand } from './Brand.jsx';
import { readHostRoom } from './gameSession.js';
import { QRPanel } from './QRCode.jsx';
import { Stage } from './Stage.jsx';
import { isSessionCode, playerUrl } from './session.js';
import { usePartyMusic } from './usePartyMusic.js';
import { useShowEffects } from './useShowEffects.js';
import { useGameNarrator } from './useGameNarrator.js';
import { narratorCueKey } from './narratorLines.js';
import { soundCueKey } from './showSoundPlan.js';
import { useRoomSync } from './useRoomSync.js';
import './arcade.css';
import './gameRedesign.css';

export function HostLobby() {
  const { code } = useParams();
  if (code && !isSessionCode(code)) return <main className="mobile-shell"><Brand /><p>Esta sesión no es válida.</p><Link to="/">Volver al plató</Link></main>;
  return <Lobby key={code ?? 'principal'} code={code} />;
}

function Lobby({ code }) {
  const [attempt, setAttempt] = useState(0);
  const [connection, setConnection] = useState(null);
  const [snapshot, setSnapshot] = useState(null);
  const [error, setError] = useState(null);
  const [arrivals, setArrivals] = useState([]);
  const [settings, setSettings] = useState(false);
  const [motion, setMotion] = useState(true);
  const [gameView, setGameView] = useState(null);
  const [actionError, setActionError] = useState(null);
  const [busy, setBusy] = useState(false);
  const [lights, setLights] = useState(0);
  const seen = useRef(null);
  const actionInFlight = useRef(false);
  const music = usePartyMusic();
  const effects = useShowEffects();
  const narrator = useGameNarrator();

  useEffect(() => {
    let current = true;
    async function open() {
      try {
        const client = await lobbyClient();
        if (!current) return;
        const { room } = await roomRpc(client, 'ensure_host_room');
        if (!current) return;
        if (code && code !== room.code) throw new LobbyError('rpc', 'NOT_AUTHORIZED');
        await roomRpc(client, 'heartbeat_host', { p_room_id: room.id });
        if (current) setConnection({ client, room });
      } catch (failure) {
        if (current) setError(failure);
      }
    }
    void open();
    return () => { current = false; };
  }, [attempt, code]);

  useEffect(() => {
    if (!arrivals.length) return;
    const timeout = setTimeout(() => setArrivals([]), 1100);
    return () => clearTimeout(timeout);
  }, [arrivals]);

  function update({ lobby: data, gameView: view }) {
    setSnapshot(data);
    if (view) {
      setGameView(previous => latestGameView(previous, view));
      setError(null);
      return;
    }
    if (seen.current) {
      const joined = data.players.filter(({ id }) => !seen.current.has(id)).map(({ id }) => id);
      if (joined.length) setArrivals(joined);
    }
    seen.current = new Set(data.players.map(({ id }) => id));
    setError(null);
  }

  useRoomSync(connection, {
    interval: 60000,
    read: (client) => readHostRoom(client, connection.room, Boolean(gameView?.match)),
    heartbeat: (client, id) => roomRpc(client, 'heartbeat_host', { p_room_id: id }),
    onData: update,
    onError: setError,
  });

  function retry() {
    seen.current = null;
    setArrivals([]);
    setError(null);
    setConnection(null);
    setSnapshot(null);
    setGameView(null);
    setActionError(null);
    setAttempt((value) => value + 1);
  }

  async function runMatch(action, expectedGame) {
    if (!connection || actionInFlight.current) return;
    actionInFlight.current = true;
    setBusy(true);
    setActionError(null);
    const { client, room } = connection;
    let roomEnded = false;
    try {
      const game = expectedGame ?? (await roomRpc(client, 'start_game', { p_room_id: room.id })).game;
      const roundStart = action === 'start' ||
        (action === 'advance' && gameView?.match?.phase === 'round_result' && game.round_number < 3);
      if (roundStart) {
        const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        for (let light = 1; light <= 5; light += 1) {
          setLights(light);
          await new Promise(resolve => setTimeout(resolve, !motion || reduced ? 0 : 270));
        }
      }
      await matchCommand(client, game, action);
    } catch (failure) {
      if (endsRoom(failure)) {
        roomEnded = true;
        setError(failure);
        return;
      }
      setActionError(failure);
    } finally {
      setLights(0);
      try {
        if (!roomEnded) await readHostRoom(client, room, Boolean(gameView?.match)).then(update, setError);
      } finally {
        actionInFlight.current = false;
        setBusy(false);
      }
    }
  }

  async function manage(operation, extra = {}) {
    if (!connection || actionInFlight.current) return;
    actionInFlight.current = true;
    setActionError(null);
    setBusy(true);
    const { client, room } = connection;
    try {
      const gameAction = ['start_answer_demo', 'close_answer_demo', 'start_vote_demo', 'close_vote_demo'].includes(operation);
      const params = gameAction ? { p_game_id: gameView.game.id } : { p_room_id: room.id, ...extra };
      await roomRpc(client, operation, params);
      if (operation === 'start_game' || gameAction) {
        update(await readHostRoom(client, room));
      } else if (operation === 'close_room') {
        setConnection(null);
        setError(new LobbyError('rpc', 'ROOM_CLOSED'));
      }
    } catch (failure) {
      if (endsRoom(failure)) setError(failure);
      else setActionError(failure);
    } finally {
      actionInFlight.current = false;
      setBusy(false);
    }
  }

  const unavailable = (!snapshot && !gameView) || endsRoom(error);
  const presence = new Map(snapshot?.players.map(({ id, status }) => [id, status]));
  const gamePlayers = gameView?.participants.map(({ player_id, ...player }) => ({
    ...player, id: player_id, status: presence.get(player_id) ?? 'disconnected',
  }));
  const connected = gamePlayers
    ? gamePlayers.filter(({ status }) => status === 'connected').length
    : snapshot?.counts.connected ?? 0;

  const duel = !unavailable && !lights && isDuelScene(gameView?.match?.phase);
  const scene = stageCue({phase:gameView?.match?.phase,
    podium:gameView?.podium,postgame:gameView?.postgame,lights});
  const soundKey = soundCueKey({
    gameId:gameView?.game?.id,roundNumber:gameView?.game?.round_number,scene,
    moment: scene === 'tiebreak' ? gameView?.podium?.turn
      : scene === 'postgame' ? gameView?.postgame?.round
      : gameView?.match?.duels?.[0]?.duel_id ?? gameView?.match?.step ?? '',
  });
  const cueOnChange = effects.cueOnChange;
  useEffect(() => { cueOnChange(soundKey,scene); }, [cueOnChange,soundKey,scene]);
  const narratorScene = !gameView?.game ? 'lobby' : scene === 'writing' ? 'answering' : scene;
  const narratorKey = narratorCueKey({
    roomId:connection?.room?.id,
    gameId:gameView?.game?.id,
    scene:narratorScene,
    round:gameView?.game?.round_number,
    turn:gameView?.podium?.turn ?? gameView?.match?.step ?? 0,
  });
  const announce = narrator.announce;
  useEffect(() => { announce(narratorKey,narratorScene,gameView?.game?.round_number ?? 0); },
    [announce,narratorKey,narratorScene]);

  return (
    <div className={`tv-shell arcade-mode ${duel ? 'tv-shell--duel' : ''}`} data-motion={motion ? undefined : 'off'}>
      {!duel && <div className="spotlights" aria-hidden="true"><i /><i /><i /></div>}
      <header className="tv-top">
        {!duel && <Brand />}
        <div className="tv-controls">
          <button className="icon-button" aria-label={music.playing ? 'Silenciar música' : 'Activar música'} aria-pressed={music.playing} onClick={music.toggleMusic}>
            {music.playing ? <Volume2 size={21} /> : <VolumeX size={21} />}
          </button>
          <button type="button" className="icon-button" aria-label={narrator.enabled ? 'Silenciar narrador' : 'Activar narrador'}
            aria-pressed={narrator.enabled} disabled={!narrator.supported} onClick={narrator.toggle}
            title="Voz del juego">{narrator.enabled ? '🎙' : '🔈'}</button>
          <button className="icon-button" aria-label="Ajustes del anfitrión" aria-expanded={settings} aria-controls="host-settings" onClick={() => setSettings(!settings)}><Settings2 size={21} /></button>
        </div>
        <section className="settings-panel" id="host-settings" hidden={!settings} aria-label="Ajustes del anfitrión">
          <h2>Ajustes del anfitrión</h2>
          <label htmlFor="volume">Volumen</label>
          <input id="volume" type="range" min="0" max="1" step=".05" value={music.volume} onChange={(event) => music.updateVolume(Number(event.target.value))} />
          <button type="button" className="button button-secondary" aria-pressed={narrator.enabled}
            disabled={!narrator.supported} onClick={narrator.toggle}>
            {narrator.enabled ? 'Silenciar narrador' : 'Activar narrador'}
          </button>
          {!narrator.supported && <p>La voz no está disponible en este navegador.</p>}
          <label className="motion-setting"><input type="checkbox" checked={motion} onChange={(event) => setMotion(event.target.checked)} /> Animaciones del juego</label>
          <div className="show-effects-setting">
            <button type="button" className="button button-secondary" aria-pressed={effects.enabled}
              onClick={() => void effects.toggleEffects()}>
              {effects.enabled ? 'Desactivar efectos del concurso' : 'Activar efectos del concurso'}
            </button>
            <label htmlFor="effects-volume">Volumen de efectos</label>
            <input id="effects-volume" type="range" min="0" max="1" step=".05"
              value={effects.volume} disabled={!effects.enabled}
              onChange={(event) => effects.setEffectsVolume(Number(event.target.value))} />
            {effects.unavailable && <p role="status">Este navegador no permite reproducir los efectos.</p>}
          </div>
          {settings && gameView && connection && !unavailable && !duel && gameView.match?.phase !== 'answering' &&
            <details className="recovery-qr"><summary>QR de reconexión</summary>
              <QRPanel url={playerUrl(connection.room.code)} code={connection.room.code} playing />
            </details>}
          {!unavailable && <div className="room-actions">
            {settings && !gameView && snapshot.players.length > 0 && <fieldset disabled={busy || Boolean(error)}>
              <legend>Participantes</legend>
              {snapshot.players.map(({ id, display_name: name }) => <button key={id} type="button" onClick={() => {
                if (window.confirm('¿Expulsar a ' + name + '?')) void manage('remove_player', { p_player_id: id });
              }}>Expulsar a {name}</button>)}
            </fieldset>}
            <button type="button" disabled={busy || Boolean(error)} onClick={() => {
              if (window.confirm('¿Cerrar esta sala para todos?')) void manage('close_room');
            }}>Cerrar sala</button>
          </div>}
        </section>
      </header>
      <main className="tv-layout">
        {unavailable ? <section className="lobby-message">
          <h1>Sala de espera</h1>
          <p role="status">{error?.message ?? 'Preparando el plató…'}</p>
          {error && (code && error.code === 'NOT_AUTHORIZED'
            ? <Link to="/">Ir a mi plató</Link>
            : <button className="button button-primary" type="button" onClick={retry}>{error.code === 'ROOM_CLOSED' ? 'Abrir una sala' : 'Reintentar'}</button>)}
        </section> : duel ? <HostMatchPanel view={gameView} lights={lights}
          disabled={busy || Boolean(error)} onAction={runMatch} /> : <Stage
          players={gamePlayers ?? snapshot.players}
          motion={motion}
          scene={scene}
          cueKey={soundKey}
          tiedPlayerIds={gameView?.podium?.required &&
            gameView.podium.phase !== 'resolved'
            ? gameView.podium.contenders?.map(player => player.player_id) : []}
          ranking={['round_result','finished'].includes(gameView?.match?.phase) &&
            (!gameView?.podium?.required || gameView.podium.phase === 'resolved')
            ? gameView.match.ranking : null}
          connected={connected}
          arrivals={gameView ? [] : arrivals} game={gameView?.game} fullMatch={Boolean(gameView?.match)}
          code={connection.room.code} url={playerUrl(connection.room.code)}
          disabled={busy || Boolean(error) || Boolean(gameView) || snapshot?.room_status !== 'lobby'}
          onStart={() => void runMatch('start')}
          startingLights={lights > 0 && <StartingLights lit={lights} />}
          writingActivity={!lights && (gameView?.podium?.required && gameView.podium.phase !== 'resolved'
            ? Object.fromEntries((gameView.podium.contenders ?? []).map(player => [player.player_id, 'pending']))
            : gameView?.match?.writing?.activity)}
          gamePanel={gameView?.match ? <>
              {gameView.match.phase === 'finished' && gameView.podium?.required && gameView.podium.phase !== 'resolved'
                ? <HostPodiumTiePanel
                    view={gameView} client={connection.client}
                    onRefresh={() => readHostRoom(connection.client, connection.room, true).then(update, setError)} />
                : <>
                    <HostMatchPanel view={gameView} lights={lights}
                      disabled={busy || Boolean(error)} onAction={runMatch} />
                    {gameView.match.phase === 'finished' && <HostPostgamePanel
                      view={gameView} client={connection.client}
                      onRefresh={() => readHostRoom(connection.client, connection.room, true).then(update, setError)} />}
                  </>}
            </>
            : lights > 0 ? <StartingLights lit={lights} />
            : gameView?.game.status === 'starting' ? <section className="match-board match-choose">
              <h2>Partida completa</h2>
              <p>Dos rondas de preguntas y una final de tres remates</p>
              <button className="button button-primary" type="button" disabled={busy || Boolean(error)}
                onClick={() => void runMatch('start', gameView.game)}>Lanzar partida completa</button>
              <details><summary>Modo de prueba</summary>
                <HostAnswerPanel view={gameView} disabled={busy || Boolean(error)} onAction={operation => void manage(operation)} />
              </details>
            </section> : gameView && <HostAnswerPanel view={gameView} disabled={busy || Boolean(error)}
              onAction={operation => void manage(operation)} />}
        />}
      </main>
      {narrator.enabled && narrator.captions && <p className="game-narrator-caption" role="status">{narrator.captions}</p>}
      <footer className="tv-footer">
        <p className="live-message" role="status">{error && !unavailable ? error.message : actionError?.message ?? (music.unavailable ? 'El navegador no ha podido reproducir la música.' : '')}</p>
      </footer>
    </div>
  );
}
