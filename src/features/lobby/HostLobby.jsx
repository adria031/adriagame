import { addTestBots, removeTestBots, isBot, runningBots } from '../testbots/testBots.js';
import { useSketch } from '../sketch/useSketch.js';
import { SketchTv } from '../../ui/sketch/SketchGame.jsx';
import { useLie } from '../mentiroso/useLie.js';
import { LieTv } from '../../ui/mentiroso/LieGame.jsx';
import { quizRpc } from '../adivinalo/quizSession.js';
import {unlockQuizAudio} from '../adivinalo/useQuizAudio.js';
import {useQuiz} from '../adivinalo/useQuiz.js';
import {startQuiz} from '../adivinalo/quizSession.js';
import {QuizTv} from '../../ui/adivinalo/QuizTv.jsx';
import { useEffect, useRef, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { endsRoom, LobbyError, lobbyClient, roomRpc } from '../../lib/supabase/lobby.js';
import { latestGameView, matchCommand } from '../match/matchSession.js';
import { HostMatchPanel } from '../match/MatchPanels.jsx';
import { PodiumActions } from '../../ui/components/PodiumActions.jsx';
import { stageCue } from './stageDirection.js';
import { HostPodiumTiePanel } from '../match/PodiumTiePanels.jsx';
import { HostAnswerPanel } from '../answers/HostAnswerPanel.jsx';
import { readHostRoom } from './gameSession.js';
import { TvStage } from '../../ui/stage/Stage.jsx';
import { ReactionLayer } from '../../ui/reactions/Reactions.jsx';
import { IntroScene, LobbyScene } from '../../ui/tv/Scenes.jsx';
import { GameBackground } from '../../ui/components/GameBackground.jsx';
import { SessionPanel, ScreenNotice } from '../../ui/components/SessionPanel.jsx';
import { isSessionCode, playerUrl } from './session.js';
import { usePartyMusic } from './usePartyMusic.js';
import { musicTrack } from './musicPlan.js';
import { useShowEffects } from './useShowEffects.js';
import { setTensionHandler } from './sfxBus.js';
import { soundCueKey } from './showSoundPlan.js';
import { useRoomSync } from './useRoomSync.js';
import { useActiveGames } from './useRoomMode.js';
import { startFiesta, useFiesta } from '../fiesta/useFiesta.js';
import { fiestaScene } from '../fiesta/presenter.js';
import { AWARDS, FiestaTv } from '../../ui/fiesta/FiestaTv.jsx';
import { Credits } from '../../ui/stagefx/Credits.jsx';
import { onStage } from '../presenter/stageBus.js';
import { useFiestaVoice } from '../../ui/fiesta/useFiestaVoice.js';
import { GameTransition } from '../../ui/components/GameTransition.jsx';
import { GameIntro, INTROS } from '../../ui/intro/GameIntro.jsx';
import { receiveRoomPing, sendRoomPing } from '../../lib/supabase/roomPing.js';
import { Recap } from '../../ui/recap/Recap.jsx';
import { ArrivalBanner, StageFx } from '../../ui/stagefx/StageFx.jsx';
import { collectLie, collectQuiz, collectRespondelo, collectSketch, recapSlides } from '../recap/recap.js';

export function HostLobby() {
  const { code } = useParams();
  if (code && !isSessionCode(code)) return <SessionPanel><p>Esta sesión no es válida.</p><Link to="/">Volver al plató</Link></SessionPanel>;
  return <Lobby key={code ?? 'principal'} code={code} />;
}

function Lobby({ code }) {
  const [attempt, setAttempt] = useState(0);
  const [connection, setConnection] = useState(null);
  // Solo se consulta el estado del juego que está en marcha (ver useActiveGames).
  const games=useActiveGames(connection?.client,connection?.room.id);
  const drawing=useSketch(connection?.client,connection?.room.id,true,{enabled:games.dibujalo});
  const lying=useLie(connection?.client,connection?.room.id,true,{enabled:games.mentiroso});
  const quiz=useQuiz(connection?.client,connection?.room.id,{host:true,enabled:games.adivinalo});
  const fiesta=useFiesta(connection?.client,connection?.room.id,true,{enabled:games.fiesta});
  const [snapshot, setSnapshot] = useState(null);
  const [error, setError] = useState(null);
  const [arrivals, setArrivals] = useState([]);
  // Entrada triunfal: los recién llegados se presentan de uno en uno.
  const [welcome, setWelcome] = useState([]);
  useEffect(() => {
    if (!welcome.length) return undefined;
    const timer = setTimeout(() => setWelcome(queue => queue.slice(1)), 2600);
    return () => clearTimeout(timer);
  }, [welcome]);
  const motion = true;
  const [gameView, setGameView] = useState(null);
  const [actionError, setActionError] = useState(null);
  const [busy, setBusy] = useState(false);
  // Cabecera animada antes de lanzar un juego suelto desde la sala: {mode, run, launching}.
  const [intro, setIntro] = useState(null);
  const [podiumRanking, setPodiumRanking] = useState(null);
  const [sessionEnded, setSessionEnded] = useState(false);
  const [lights, setLights] = useState(0);
  const seen = useRef(null);
  const actionInFlight = useRef(false);
  const music = usePartyMusic();
  const setTension = music.setTension;
  useEffect(() => { setTensionHandler(setTension); return () => setTensionHandler(null); }, []); // eslint-disable-line react-hooks/exhaustive-deps
  const effects = useShowEffects();
  const audioStarted = useRef(false);
  function enableAudio() {
    if (audioStarted.current) return;
    audioStarted.current = true;
    void music.toggleMusic();
    void effects.toggleEffects();
  }
  useEffect(() => {
    const unlock = () => enableAudio();
    window.addEventListener('pointerdown', unlock, {once:true});
    window.addEventListener('keydown', unlock, {once:true});
    return () => { window.removeEventListener('pointerdown', unlock); window.removeEventListener('keydown', unlock); };
  }, []);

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

  function update({ lobby: data, gameView: view, quizActive }) {
    setSnapshot(data);
    if (view) {
      setGameView(previous => latestGameView(previous, view));
      setError(null);
      return;
    }
    if (quizActive || data.room_status === 'lobby') setGameView(null);
    if (seen.current) {
      const joined = data.players.filter(({ id }) => !seen.current.has(id)).map(({ id }) => id);
      if (joined.length) {
        setArrivals(joined);
        setWelcome(queue => [...queue, ...data.players.filter(({ id }) => joined.includes(id))].slice(-8));
      }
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
      const roundStart = action === 'start';
      if (roundStart) {
        const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        for (let light = 1; light <= 5; light += 1) {
          setLights(light);
          await new Promise(resolve => setTimeout(resolve, !motion || reduced ? 0 : 1600));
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

  async function launchQuiz(){
    if(!connection||actionInFlight.current)return;
    actionInFlight.current=true;setBusy(true);setActionError(null);
    try{enableAudio();unlockQuizAudio();await startQuiz(connection.client,connection.room.id);}catch(e){setActionError(e);}finally{actionInFlight.current=false;setBusy(false);}
  }
  async function launchLie() {
    if (!connection || actionInFlight.current) return;
    actionInFlight.current=true;
    setBusy(true);
    setActionError(null);
    try {
      enableAudio();
      await quizRpc(connection.client,'lie_start',{p_room_id:connection.room.id});
    } catch (failure) {
      setActionError(failure);
    } finally {
      actionInFlight.current=false;
      setBusy(false);
    }
  }
  async function launchDraw() {
    if (!connection || actionInFlight.current) return;
    actionInFlight.current=true;
    setBusy(true);
    setActionError(null);
    try {
      enableAudio();
      await quizRpc(connection.client,'sketch_start',{p_room_id:connection.room.id});
    } catch (failure) {
      setActionError(failure);
    } finally {
      actionInFlight.current=false;
      setBusy(false);
    }
  }

  async function launchFiesta(kind = 'new') {
    if (!connection || actionInFlight.current) return;
    actionInFlight.current = true;
    setBusy(true);
    setActionError(null);
    try {
      enableAudio();
      await startFiesta(connection.client, connection.room.id, kind);
      setGameView(null);
      fiesta.refresh();
    } catch (failure) {
      setActionError(failure);
    } finally {
      actionInFlight.current = false;
      setBusy(false);
    }
  }

  async function leaveFiesta(close) {
    if (!connection || actionInFlight.current || !fiesta.view) return;
    actionInFlight.current = true;
    setBusy(true);
    setActionError(null);
    const { client, room } = connection;
    try {
      await quizRpc(client, 'fiesta_leave', { p_room_id: room.id, p_match: fiesta.view.id, p_close: close });
      setGameView(null);
      if (close) {
        setConnection(null);
        setSessionEnded(true);
      } else {
        fiesta.refresh();
        update(await readHostRoom(client, room, false));
      }
    } catch (failure) {
      setActionError(failure);
    } finally {
      actionInFlight.current = false;
      setBusy(false);
    }
  }

  async function leavePodium(gameId, { close = false, restart } = {}) {
    if (!connection || actionInFlight.current) return;
    actionInFlight.current = true;
    setBusy(true);
    setActionError(null);
    const { client, room } = connection;
    try {
      if (lying.view?.id === gameId) {
        await quizRpc(client,'lie_leave',{p_room_id:room.id,p_match:gameId,p_close:close});
      } else if (drawing.view?.id === gameId) {
        await quizRpc(client,'sketch_leave',{p_room_id:room.id,p_match:gameId,p_close:close});
      } else {
        await roomRpc(client, 'leave_game_podium', { p_room_id: room.id, p_game_id: gameId, p_close: close });
      }
      setGameView(null);
      setPodiumRanking(null);
      if (close) {
        setConnection(null);
        setSessionEnded(true);
      } else {
        update(await readHostRoom(client, room, false));
      }
    } catch (failure) {
      setActionError(failure);
      restart = undefined;
    } finally {
      actionInFlight.current = false;
      setBusy(false);
    }
    await restart?.();
  }

  async function showRespondeloChampionship() {
    try {
      const result = await roomRpc(connection.client, 'respondelo_room_championship', { p_room_id: connection.room.id });
      setPodiumRanking(result.ranking);
    } catch (failure) {
      setActionError(failure);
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

  // La Gran Fiesta: su pantalla manda antes, entre y después de los minijuegos.
  const fiestaPhase = fiesta.view?.phase;
  const childDone = fiestaPhase === 'playing' && (fiesta.view.stage?.finished || drawing.view?.phase === 'finished' || lying.view?.phase === 'finished'
    || quiz.view?.phase === 'finished' || gameView?.match?.phase === 'finished');
  const showFiesta = Boolean(fiesta.view) && (fiestaPhase !== 'playing' || childDone);
  const fiestaChild = fiestaPhase === 'playing' ? fiesta.view.stage?.mode + ':' + fiesta.view.stage?.child_id : null;
  useEffect(() => {
    if (!connection || !fiestaChild?.startsWith('respondelo')) return;
    // Respóndelo empieza en el servidor: la TV recoge su partida al momento.
    void readHostRoom(connection.client, connection.room, true).then(update, () => {});
  }, [fiestaChild]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { if (fiestaPhase && fiestaPhase !== 'playing') setGameView(null); }, [fiestaPhase]);
  // Transición especial de Fiesta al pasar de La Bola al minijuego.
  const [fiestaWipe, setFiestaWipe] = useState(false);
  const previousFiestaPhase = useRef(null);
  useEffect(() => {
    if (previousFiestaPhase.current === 'howto' && fiestaPhase === 'playing') setFiestaWipe(true);
    previousFiestaPhase.current = fiestaPhase;
  }, [fiestaPhase]);
  const [voiceLine, setVoiceLine] = useState(null);
  useFiestaVoice(showFiesta ? fiesta.view : null, fiesta.elapsed, audioStarted.current, music.setDucked, setVoiceLine);

  const scene = showFiesta ? fiestaScene(fiestaPhase) : lying.view ? ({vote:'voting',reveal:'reveal',scores:'scores',finished:'podium',intro:'intro'}[lying.view.phase] ?? 'writing') : drawing.view ? ({vote:'voting',reveal:'reveal',scores:'scores',finished:'podium',intro:'intro'}[drawing.view.phase] ?? 'writing') : quiz.view ? ({round_intro:'intro',question:'question',answering:'voting',reveal:'reveal',round_result:'scores',finished:'podium'}[quiz.view.phase] ?? 'lobby') : stageCue({phase:gameView?.match?.phase,
    podium:gameView?.podium,postgame:gameView?.postgame,lights});
  const soundKey = soundCueKey({
    gameId:lying.view?.id ?? drawing.view?.id ?? gameView?.game?.id,roundNumber:gameView?.game?.round_number,scene,
    moment: scene === 'tiebreak' ? gameView?.podium?.turn
      : scene === 'postgame' ? gameView?.postgame?.round
      : gameView?.match?.duels?.[0]?.duel_id ?? gameView?.match?.step ?? '',
  });
  const cueOnChange = effects.cueOnChange;
  useEffect(() => { if(!quiz.view && !showFiesta) cueOnChange(lying.view ? lying.view.id+'/'+lying.view.version : drawing.view ? drawing.view.id+'/'+drawing.view.version : soundKey,scene); }, [cueOnChange,soundKey,scene,Boolean(quiz.view),drawing.view?.version,lying.view?.version,showFiesta]);
  const track = musicTrack({fiestaPhase,showFiesta,drawingPhase:drawing.view?.phase,liePhase:lying.view?.phase,quizPhase:quiz.view?.phase,
    matchScene:scene,inMatch:Boolean(gameView?.match) || lights > 0,inFiesta:Boolean(fiesta.view)});
  useEffect(() => { music.setTrack(track); }, [track]); // eslint-disable-line react-hooks/exhaustive-deps
  const phase = gameView?.match?.phase;
  const lastArrival = arrivals.at(-1);
  useEffect(() => {
    if (lastArrival) cueOnChange(`arrival:${lastArrival}`, 'writing');
  }, [cueOnChange, lastArrival]);
  useEffect(() => {
    if (lights > 0) cueOnChange(`${gameView?.game.id}:lights:${lights}`, 'writing');
    if (phase === 'option_a' || phase === 'option_b') {
      cueOnChange(`${soundKey}:${phase}`, phase === 'option_a' ? 'writing' : 'question');
    }
  }, [cueOnChange, phase, lights, soundKey, gameView?.game.id]);

  // Lanza el juego cuando acaba su cabecera; la cabecera se queda hasta que llega la partida (o falla).
  function withIntro(mode, run) {
    return () => {
      if (intro || busy) return;
      enableAudio();
      if (mode === 'adivinalo') unlockQuizAudio();
      setIntro({ mode, run, launching: false });
    };
  }
  const gameArrived = Boolean(lying.view || drawing.view || quiz.view || gameView || lights > 0 || showFiesta);
  useEffect(() => {
    if (!intro?.launching) return undefined;
    if (gameArrived || actionError || error) { setIntro(null); return undefined; }
    const safety = setTimeout(() => setIntro(null), 5000);
    return () => clearTimeout(safety);
  }, [intro, gameArrived, actionError, error]);
  function introDone() {
    setIntro(current => current && { ...current, launching: true });
    // En cuanto la partida existe, la tele y los móviles la leen ya (sin esperar a su siguiente consulta).
    void Promise.resolve(intro?.run()).finally(() => {
      receiveRoomPing({ kind: 'refresh' });
      sendRoomPing({ kind: 'refresh' });
    });
  }
  // Resumen de la partida (juegos sueltos): la tele apunta los mejores momentos y los enseña antes del podio.
  useEffect(() => { collectLie(lying.view); }, [lying.view?.id, lying.view?.phase, lying.view?.number]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { collectSketch(drawing.view); }, [drawing.view?.id, drawing.view?.phase, drawing.view?.deadline]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { collectQuiz(quiz.view); }, [quiz.view?.id, quiz.view?.phase, quiz.view?.position]); // eslint-disable-line react-hooks/exhaustive-deps
  const revealDuels = gameView?.match?.phase === 'reveal' ? gameView.match.duels?.map(duel => duel.duel_id + ':' + duel.options?.map(o => o.votes).join()).join() : null;
  useEffect(() => { if (gameView?.match) collectRespondelo(gameView.game.id, gameView.match); }, [revealDuels]); // eslint-disable-line react-hooks/exhaustive-deps
  const finishedGame = fiesta.view ? null
    : lying.view?.phase === 'finished' ? { key: 'lie/' + lying.view.id, mode: 'mentiroso', players: lying.view.players }
    : drawing.view?.phase === 'finished' ? { key: 'sketch/' + drawing.view.id, mode: 'dibujalo', players: drawing.view.players }
    : quiz.view?.phase === 'finished' ? { key: 'quiz/' + quiz.view.id, mode: 'adivinalo',
      players: quiz.view.players.map(player => ({ ...player, player_id: player.id, display_name: player.name })) }
    : gameView?.match?.phase === 'finished' ? { key: 'match/' + gameView.game.id, mode: 'respondelo', players: gameView.participants } : null;
  const [recap, setRecap] = useState(null);
  useEffect(() => {
    if (!finishedGame) { setRecap(null); return; }
    let seen = [];
    try { seen = JSON.parse(sessionStorage.getItem('adriagame:recap:shown')) ?? []; } catch { /* sin almacenamiento */ }
    if (seen.includes(finishedGame.key)) return;
    try { sessionStorage.setItem('adriagame:recap:shown', JSON.stringify([...seen, finishedGame.key].slice(-50))); } catch { /* idem */ }
    const slides = recapSlides(finishedGame.key, finishedGame.players);
    if (slides.length >= 2) setRecap({ key: finishedGame.key, title: INTROS[finishedGame.mode].title, slides: slides.slice(0, 4) });
  }, [finishedGame?.key]); // eslint-disable-line react-hooks/exhaustive-deps
  // Modo abuelo: la sala de espera avisa si algún jugador lo tiene puesto (el servidor ya da el tiempo extra).
  const inLobby = Boolean(connection?.room?.id) && !gameView && !lying.view && !drawing.view && !quiz.view && !showFiesta;
  const [slowMode, setSlowMode] = useState(null);
  // Modo test secreto: si se lanza la Fiesta con un solo jugador, la tele añade 3 jugadores de prueba que juegan
  // solos (testBots.js). Al volver a la sala de espera se quitan sin que se note.
  const lobbyPlayers = snapshot?.players ?? [];
  const testRan = useRef(false);
  async function launchFiestaOrTest() {
    if (lobbyPlayers.length === 1 && !lobbyPlayers.some(isBot)) {
      if (actionInFlight.current) return;
      setBusy(true);
      try { await addTestBots(connection.room); testRan.current = true; } catch (failure) { console.warn('Modo test', failure); }
      finally { setBusy(false); }
    }
    await launchFiesta('new');
  }
  const testPlayed = useRef(false);
  useEffect(() => {
    if (!testRan.current) return;
    if (!inLobby) { testPlayed.current = true; return; }
    if (!testPlayed.current || snapshot?.room_status !== 'lobby') return;
    testRan.current = false;
    testPlayed.current = false;
    void removeTestBots(connection.client, connection.room, lobbyPlayers);
  }, [inLobby, snapshot?.room_status]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    if (!inLobby) return undefined;
    let alive = true;
    const read = () => quizRpc(connection.client, 'room_slow_mode', { p_room_id: connection.room.id })
      .then(data => { if (alive) setSlowMode(data); }, () => {});
    void read();
    const timer = setInterval(read, 3000);
    return () => { alive = false; clearInterval(timer); };
  }, [inLobby, connection?.room?.id]); // eslint-disable-line react-hooks/exhaustive-deps
  // Créditos finales (botón «Créditos» en cualquier podio).
  const [credits, setCredits] = useState(false);
  useEffect(() => onStage(event => { if (event.type === 'credits') setCredits(true); }), []);
  function creditsCast() {
    if (fiesta.view) {
      const list = fiesta.view.players;
      return { players: list, champion: list.find(player => player.rank === 1),
        awards: (fiesta.view.awards ?? []).map(award => ({ title: AWARDS[award.award]?.title ?? award.award,
          names: award.players.map(id => list.find(player => player.player_id === id)?.display_name).filter(Boolean) })) };
    }
    const ranking = lying.view?.ranking ?? drawing.view?.ranking ?? gameView?.match?.ranking
      ?? (quiz.view ? [...quiz.view.players].sort((a, b) => b.points - a.points).map((player, index) => ({ player_id: player.id, rank: index + 1 })) : null);
    const players = finishedGame?.players ?? snapshot?.players ?? [];
    const top = ranking?.find(row => row.rank === 1);
    return { players, champion: top && players.find(player => (player.player_id ?? player.id) === top.player_id), awards: [] };
  }
  const refreshFinished = () => readHostRoom(connection.client, connection.room, true).then(update, setError);
  const end = gameView?.match?.phase === 'finished';
  const tie = end && gameView.podium?.required && gameView.podium.phase !== 'resolved';
  const podiumActions = end && <PodiumActions busy={busy}
    onRematch={() => leavePodium(gameView.game.id, { restart: () => runMatch('start') })}
    onChampionship={showRespondeloChampionship}
    onLobby={() => leavePodium(gameView.game.id)}
    onClose={() => leavePodium(gameView.game.id, { close: true })} />;
  return <TvStage motion={motion}>
    {sessionEnded ? <SessionPanel television><h1>Sesión finalizada</h1>
      <button type="button" onClick={() => { setSessionEnded(false); retry(); }}>Nueva sesión</button>
    </SessionPanel> : recap ? <Recap key={recap.key} title={recap.title} slides={recap.slides} motion={motion} onDone={() => setRecap(null)} />
      : showFiesta ? <FiestaTv fiesta={fiesta} cue={cueOnChange} busy={busy} caption={voiceLine} waitingStars={childDone && fiestaPhase === 'playing'}
      actions={{ onRematch: () => launchFiesta('rematch'), onChampionship: () => launchFiesta('championship'),
        onLobby: () => leaveFiesta(false), onClose: () => leaveFiesta(true) }} />
      : lying.view ? <LieTv {...lying} cue={cueOnChange} busy={busy} onRematch={launchLie}
      onLobby={() => leavePodium(lying.view.id)} onClose={() => leavePodium(lying.view.id,{close:true})} />
      : drawing.view ? <SketchTv {...drawing} cue={cueOnChange} busy={busy} onRematch={launchDraw}
      onLobby={() => leavePodium(drawing.view.id)} onClose={() => leavePodium(drawing.view.id,{close:true})} />
      : quiz.view ? <QuizTv view={quiz.view} remaining={quiz.remaining} motion={motion} busy={busy}
      onRematch={launchQuiz} onLobby={() => leavePodium(quiz.view.id)}
      onClose={() => leavePodium(quiz.view.id, { close: true })} /> : unavailable ? <SessionPanel television>
      <h1>Sala de espera</h1>
      <p role="status">{error?.message ?? 'Preparando la partida…'}</p>
      {error && (code && error.code === 'NOT_AUTHORIZED'
        ? <Link to="/">Volver al juego</Link>
        : <button type="button" onClick={retry}>{error.code === 'ROOM_CLOSED' ? 'Volver a jugar' : 'Reintentar'}</button>)}
    </SessionPanel> : tie ? <HostPodiumTiePanel motion={motion} view={gameView} client={connection.client} onRefresh={refreshFinished} />
      : gameView?.match ? <>
        <HostMatchPanel view={gameView} lights={lights} motion={motion} disabled={busy || Boolean(error)} onAction={runMatch}
          podiumActions={podiumActions} podiumRanking={podiumRanking} onBackToPodium={() => setPodiumRanking(null)} />
      </> : lights > 0 ? <><GameBackground scene="intro" motion={motion} /><IntroScene lit={lights} /></>
        : !gameView ? <>
          <GameBackground scene="lobby" motion={motion} />
          <LobbyScene players={snapshot.players} connected={connected} arrivals={arrivals} url={playerUrl(connection.room.code)}
            disabled={busy || Boolean(error) || snapshot.room_status !== 'lobby'}
            slow={slowMode} secretTest
            launchers={{ fiesta: () => void launchFiestaOrTest(), mentiroso: withIntro('mentiroso', launchLie), dibujalo: withIntro('dibujalo', launchDraw),
              adivinalo: withIntro('adivinalo', launchQuiz), respondelo: withIntro('respondelo', () => runMatch('start')) }} />
        </> : gameView.game.status === 'starting' ? <SessionPanel television>
          <h1>Partida completa</h1>
          <p>Dos rondas de preguntas y una final de tres remates</p>
          <button type="button" disabled={busy || Boolean(error)}
            onClick={() => void runMatch('start', gameView.game)}>Lanzar partida completa</button>
        </SessionPanel> : <SessionPanel television><HostAnswerPanel view={gameView} disabled={busy || Boolean(error)}
          onAction={operation => void manage(operation)} /></SessionPanel>}
    <ReactionLayer client={connection?.client} room={connection?.room.id} enabled={games.fiesta} />
    <StageFx />
    {credits && <Credits {...creditsCast()} motion={motion} onDone={() => setCredits(false)} />}
    {inLobby && !intro && <ArrivalBanner key={welcome[0]?.id} player={welcome[0]} />}
    {intro && <GameIntro mode={intro.mode} players={snapshot?.players ?? []} motion={motion} hold={intro.launching} countdown onDone={introDone}
      onCountdown={elapsed => sendRoomPing({ kind: 'countdown', elapsed: Math.round(elapsed) })} />}
    {fiestaWipe && <GameTransition scene="fiesta" onCovered={() => {}} onDone={() => setFiestaWipe(false)} />}
    <ScreenNotice>{error && !unavailable ? error.message : actionError?.message ??
      (music.unavailable ? 'El navegador no ha podido reproducir la música.' : '')}</ScreenNotice>
  </TvStage>;
}
