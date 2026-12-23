import { useSketch } from '../sketch/useSketch.js';
import { useLie } from '../mentiroso/useLie.js';
import { LieMobile } from '../../ui/mentiroso/LieGame.jsx';
import { SketchMobile } from '../../ui/sketch/SketchGame.jsx';
import {useQuiz} from '../adivinalo/useQuiz.js';
import {QuizMobile} from '../../ui/adivinalo/QuizMobile.jsx';
import { useFiesta } from '../fiesta/useFiesta.js';
import { FiestaMobile } from '../../ui/fiesta/FiestaMobile.jsx';
import { useEffect, useRef, useState } from 'react';
import { useParams } from 'react-router-dom';
import { endsRoom, LobbyError, lobbyClient, roomRpc } from '../../lib/supabase/lobby.js';
import { PlayerVotingPanel } from '../voting/VotingPanels.jsx';
import { PlayerMatchPanel } from '../match/MatchPanels.jsx';
import { latestGameView } from '../match/matchSession.js';
import { PlayerAnswer } from '../answers/PlayerAnswer.jsx';
import { CharacterPicker, JoinScreen, WaitScreen } from '../../ui/mobile/Screens.jsx';
import { MobileStage } from '../../ui/stage/Stage.jsx';
import { SessionPanel } from '../../ui/components/SessionPanel.jsx';
import { AVATARS } from '../lobby/avatars.js';
import { readPlayerGame, readPlayerRoom } from '../lobby/gameSession.js';
import { isSessionCode } from '../lobby/session.js';
import { useRoomSync } from '../lobby/useRoomSync.js';
import { useActiveGames } from '../lobby/useRoomMode.js';
import { ReactionBar } from '../../ui/reactions/Reactions.jsx';
import { HowtoHelp } from '../../ui/howto/MobileHowto.jsx';
import { useTurnBuzz } from './useTurnBuzz.js';
import { applyBigText, useBigText } from './bigText.js';
import './bigText.css';
import { quizRpc } from '../adivinalo/quizSession.js';
import { highlights, recordMoment, rememberMyDuel, revealMoment, seenOnce, winnerMoment } from './showMoments.js';
import { ShowMoments } from '../../ui/show/ShowMoments.jsx';
import { BigCountdown, COUNTDOWN_MS } from '../../ui/stagefx/StageFx.jsx';
import { onRoomPing } from '../../lib/supabase/roomPing.js';
import { HOWTO_COUNTDOWN_AT } from '../../ui/fiesta/FiestaTv.jsx';
import { AWARDS } from '../../ui/fiesta/FiestaTv.jsx';
import { asset } from '../../ui/adapters/media.js';


// Una clave distinta cada vez que al jugador le toca actuar (responder, dibujar, votar, mentir); null si no.
function turnKey({ fiesta, lying, drawing, quiz, match }) {
  if (fiesta) return fiesta.phase === 'final_vote' && !fiesta.final?.voted ? 'fiesta/' + fiesta.id + '/' + fiesta.version : null;
  if (lying) {
    if (lying.phase === 'write' && !lying.my_lie) return 'lie/' + lying.id + '/' + lying.version;
    if (lying.phase === 'vote' && !lying.excluded && !lying.voted) return 'lie/' + lying.id + '/' + lying.version;
    return null;
  }
  if (drawing) {
    if (drawing.phase === 'draw' && drawing.tasks?.some(task => !task.confirmed)) return 'sketch/' + drawing.id + '/' + drawing.version;
    if (drawing.phase === 'vote' && !drawing.excluded && !drawing.voted) return 'sketch/' + drawing.id + '/' + drawing.version;
    return null;
  }
  if (quiz) return quiz.phase === 'answering' ? 'quiz/' + quiz.id + '/' + quiz.position : null;
  if (match?.phase === 'answering' && match.my_question && !match.my_question.submitted) return 'match/' + match.my_question.duel_id;
  if (match?.phase === 'voting' && match.duels?.some(duel => duel.can_vote && !duel.my_vote)) return 'vote/' + match.duels[0].duel_id;
  return null;
}

export function PlayerEntry() {
  const { code } = useParams();
  return isSessionCode(code) ? <EntryForm key={code} code={code} />
    : <MobileStage><SessionPanel><h1>Sesión inválida</h1><p>Escanea de nuevo el QR de la televisión.</p></SessionPanel></MobileStage>;
}

function EntryForm({ code }) {
  const [attempt, setAttempt] = useState(0);
  const [connection, setConnection] = useState(null);
  const [joined, setJoined] = useState(null);
  const [player, setPlayer] = useState(null);
  // Solo se consulta el estado del juego que está en marcha (ver useActiveGames).
  const games=useActiveGames(joined?.client,joined?.room.id);
  const drawing=useSketch(joined?.client,joined?.room.id,false,{enabled:games.dibujalo});
  const lying=useLie(joined?.client,joined?.room.id,false,{enabled:games.mentiroso});
  const quiz=useQuiz(joined?.client,joined?.room.id,{enabled:games.adivinalo});
  const fiesta=useFiesta(joined?.client,joined?.room.id,false,{enabled:games.fiesta});
  const [gameView, setGameView] = useState(null);
  const [editing, setEditing] = useState(false);
  const [name, setName] = useState('');
  const [avatarId, setAvatarId] = useState(AVATARS[0].id);
  const [characterId, setCharacterId] = useState(null);
  const accessoryId = 'none';
  const [inventory, setInventory] = useState(null);
  const [inventoryError, setInventoryError] = useState(null);
  const [inventoryRetry, setInventoryRetry] = useState(0);
  const [error, setError] = useState(null);
  const [syncError, setSyncError] = useState(null);
  const [busy, setBusy] = useState(false);
  const submission = useRef(false);
  const confirmation = useRef(null);
  const characterSelection = connection?.room.character_selection === true;
  const showPicker = characterSelection && !gameView && (!player || editing);
  const chosenProfile = gameView?.me ?? (player && !editing ? player : null);
  const canChoose = inventory?.enabled.includes(characterId) &&
    !inventory.reservations.some(item => item.character_id === characterId && !item.mine);

  useEffect(() => {
    let current = true;
    async function open() {
      let resolved;
      try {
        const client = await lobbyClient();
        if (!current) return;
        const { room, player: existing, gameView: view } = await readPlayerRoom(client, code);
        const next = { client, room };
        resolved = next;
        if (!current) return;
        if (view) {
          await roomRpc(client, 'heartbeat_player', { p_room_id: room.id });
          if (current) {
            setConnection(next);
            setJoined(next);
            setGameView(view);
          }
          return;
        }
        if (!existing) {
          setConnection(next);
          return;
        }
        setName(existing.display_name);
        setAvatarId(existing.avatar_id);
        setCharacterId(existing.character_id ?? null);

        if (existing.status === 'removed') throw new LobbyError('rpc', 'PLAYER_REMOVED');
        if (existing.status === 'expired') throw new LobbyError('rpc', 'PLAYER_EXPIRED');
        await roomRpc(client, 'heartbeat_player', { p_room_id: room.id });
        if (current) {
          setConnection(next);
          setPlayer(existing);
          setJoined(next);
        }
      } catch (failure) {
        if (!current) return;
        if (failure.code === 'PLAYER_EXPIRED' && resolved) setConnection(resolved);
        setError(failure);
      }
    }
    void open();
    return () => { current = false; };
  }, [attempt, code]);

  useEffect(() => {
    if (gameView || (player && !editing)) confirmation.current?.focus();
  }, [gameView?.game.id, player?.id, editing]);

  useEffect(() => {
    if (!showPicker) return;
    let active = true;
    let timer;
    function refresh() {
      void roomRpc(connection.client, 'get_room_characters', { p_code: code }).then(data => {
        if (!active) return;
        setInventory(data);
        setInventoryError(null);
      }, failure => {
        if (active) setInventoryError(failure);
      }).finally(() => {
        if (active) timer = setTimeout(refresh, 4000);
      });
    }
    refresh();
    return () => { active = false; clearTimeout(timer); };
  }, [showPicker, connection, code, inventoryRetry]);

  function handleSyncError(failure) {
    if (!endsRoom(failure)) {
      setSyncError(failure);
      return;
    }
    setJoined(null);
    setPlayer(null);
    setGameView(null);
    setEditing(false);
    setSyncError(null);
    setError(failure);
  }

  function showGame(view) {
    setGameView(previous => latestGameView(previous, view));
    setEditing(false);
    setError(null);
    setSyncError(null);
  }

  function updatePlayerRoom({ player: record, gameView: view }) {
    if (view) {
      showGame(view);
      return;
    }
    if (!record) {
      handleSyncError(new LobbyError('rpc', 'NOT_AUTHORIZED'));
      return;
    }
    if (['removed', 'expired'].includes(record.status)) {
      handleSyncError(new LobbyError('rpc', record.status === 'removed' ? 'PLAYER_REMOVED' : 'PLAYER_EXPIRED'));
      return;
    }
    setGameView(null);
    setPlayer(record);
    setSyncError(null);
  }

  useRoomSync(joined, {
    interval: 30000,
    read: (client) => readPlayerRoom(client, code),
    heartbeat: (client, id) => roomRpc(client, 'heartbeat_player', { p_room_id: id }),
    onData: updatePlayerRoom,
    onError: handleSyncError,
  });

  async function refreshGame() {
    try {
      updatePlayerRoom(await readPlayerRoom(connection.client, code));
    } catch (failure) {
      handleSyncError(failure);
    }
  }

  // La Gran Fiesta: su pantalla manda antes, entre y después de los minijuegos.
  const fiestaPhase = fiesta.view?.phase;
  const showFiesta = Boolean(fiesta.view) && (fiestaPhase !== 'playing' || fiesta.view.stage?.finished
    || drawing.view?.phase === 'finished' || lying.view?.phase === 'finished' || quiz.view?.phase === 'finished' || gameView?.match?.phase === 'finished');
  const fiestaChild = fiestaPhase === 'playing' ? fiesta.view.stage?.mode + ':' + fiesta.view.stage?.child_id : null;
  useEffect(() => {
    if (connection && fiestaChild?.startsWith('respondelo')) void refreshGame();
  }, [fiestaChild]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { if (fiestaPhase && fiestaPhase !== 'playing') setGameView(null); }, [fiestaPhase]);

  function retry() {
    setConnection(null);
    setJoined(null);
    setPlayer(null);
    setGameView(null);
    setInventory(null);
    setInventoryError(null);
    setEditing(false);
    setError(null);
    setSyncError(null);
    setAttempt((value) => value + 1);
  }

  async function enter(event) {
    event.preventDefault();
    if (!connection || submission.current ||
      (characterSelection && (!canChoose || inventoryError))) return;
    if (!name.trim()) {
      setError(new LobbyError('rpc', 'INVALID_NAME'));
      event.currentTarget.elements.namedItem('playerName').focus();
      return;
    }
    submission.current = true;
    setBusy(true);
    setError(null);
    const { client, room } = connection;
    const profile = { p_name: name.trim(), p_avatar_id: avatarId };
    try {
      const result = characterSelection
        ? await roomRpc(client, 'choose_room_character', {
          p_code: code, p_name: profile.p_name, p_character_id: characterId, p_accessory_id: accessoryId,
        })
        : await (editing
          ? roomRpc(client, 'update_my_profile', { p_room_id: room.id, ...profile })
          : roomRpc(client, 'join_room', { p_code: code, ...profile }));
      setPlayer(result.player);
      setJoined(connection);
      setEditing(false);
    } catch (failure) {
      if (failure.code === 'ROOM_CLOSED') {
        try {
          const view = await readPlayerGame(client, code);
          setJoined(connection);
          showGame(view);
        } catch (gameFailure) {
          const error = gameFailure.code === 'NOT_AUTHORIZED' ? failure : gameFailure;
          if (endsRoom(error)) handleSyncError(error);
          else setError(error);
        }
      } else if (failure.code === 'CHARACTER_TAKEN') {
        setError(failure);
        setInventoryRetry(value => value + 1);
      } else if (endsRoom(failure)) handleSyncError(failure);
      else setError(failure);
    } finally {
      submission.current = false;
      setBusy(false);
    }
  }

  // Reacciones: mientras se enseñan respuestas, dibujos, mentiras o resultados (nunca mientras hay que escribir o dibujar).
  const reacting = showFiesta ? ['final_show','final_vote','final_reveal','podium','awards'].includes(fiestaPhase)
    : lying.view ? ['reveal','scores'].includes(lying.view.phase)
    : drawing.view ? ['vote','reveal','scores'].includes(drawing.view.phase)
    : quiz.view ? ['reveal','round_result'].includes(quiz.view.phase)
    : ['question','option_a','option_b','voting','reveal','round_result'].includes(gameView?.match?.phase);
  const reactionBar = reacting && joined ? <ReactionBar client={joined.client} room={joined.room.id} /> : null;
  // «¿Cómo se juega?»: botón en la esquina durante cada juego; en la presentación de un juego suelto se abre solo.
  const helpMode = showFiesta ? null : lying.view ? 'mentiroso' : drawing.view ? 'dibujalo' : quiz.view ? 'adivinalo'
    : gameView?.match ? 'respondelo' : null;
  const helpEnded = ['finished','scores','round_result'].includes(lying.view?.phase ?? drawing.view?.phase ?? quiz.view?.phase ?? gameView?.match?.phase);
  // Se abre sola la primera vez en cada partida suelta (en la Fiesta ya se explica en su pantalla de «cómo se juega»).
  const helpAuto = fiesta.view ? null
    : lying.view ? (['intro','write'].includes(lying.view.phase) && lying.view.number === 1 ? 'lie/' + lying.view.id : null)
    : drawing.view ? (['intro','draw'].includes(drawing.view.phase) && drawing.view.round === 1 ? 'sketch/' + drawing.view.id : null)
    : quiz.view ? (quiz.view.phase === 'round_intro' && quiz.view.round === 1 ? 'quiz/' + quiz.view.id : null)
    : gameView?.match?.phase === 'answering' && gameView.game.round_number === 1 && gameView.match.step === 1 ? 'match/' + gameView.game.id : null;
  // En Adivínalo las preguntas van con prisa: la ayuda se cierra sola al salir la primera.
  const helpClose = Boolean(quiz.view) && quiz.view.phase !== 'round_intro';
  // Vibra cuando al jugador le toca hacer algo (en iPhone el navegador no deja vibrar).
  useTurnBuzz(turnKey({ fiesta: showFiesta ? fiesta.view : null, lying: lying.view, drawing: drawing.view, quiz: quiz.view, match: gameView?.match }));
  // El móvil como parte del show: redoble y resultado propio en cada revelación, corona al ganador y ficha final.
  const matchView = gameView?.match ? gameView : null;
  const matchMe = matchView?.participants.find(p => p.player_id === matchView.me.player_id) ?? matchView?.me;
  const quizMe = quiz.view?.me ?? player?.id ?? gameView?.me?.player_id;
  const childViews = showFiesta ? {} : { lying: lying.view, drawing: drawing.view, quiz: quiz.view, match: matchView?.match };
  const reveal = revealMoment({ fiesta: showFiesta ? fiesta.view : null, fiestaElapsed: fiesta.elapsed, ...childViews, quizMe,
    matchGameId: matchView?.game.id, myName: matchMe?.display_name });
  const finale = winnerMoment({ fiesta: showFiesta ? fiesta.view : null, fiestaElapsed: fiesta.elapsed, inFiesta: Boolean(fiesta.view), ...childViews,
    quizMe, matchView });
  const scope = fiesta.view ? 'fiesta/' + fiesta.view.id : lying.view ? 'lie/' + lying.view.id : drawing.view ? 'sketch/' + drawing.view.id
    : quiz.view ? 'quiz/' + quiz.view.id : matchView ? 'match/' + matchView.game.id : null;
  const showMe = showFiesta ? fiesta.view.players.find(p => p.player_id === fiesta.view.me)
    : lying.view ? lying.view.players.find(p => p.player_id === lying.view.me)
    : drawing.view ? drawing.view.players.find(p => p.player_id === drawing.view.me)
    : quiz.view ? (q => q && { ...q, player_id: q.id, display_name: q.name })(quiz.view.players.find(p => p.id === quizMe))
    : matchMe;
  // Modo abuelo: textos más grandes en este móvil.
  const bigText = useBigText();
  useEffect(() => { applyBigText(bigText); }, [bigText]);
  useEffect(() => () => applyBigText(false), []);
  // El servidor da más tiempo a la sala mientras algún jugador tenga el modo abuelo (se avisa al entrar y al cambiarlo).
  const slowRoom = player && joined ? joined.room.id : null;
  useEffect(() => {
    if (!slowRoom || !joined?.client) return;
    void quizRpc(joined.client, 'set_slow_mode', { p_room_id: slowRoom, p_on: bigText }).catch(() => {});
  }, [slowRoom, bigText]); // eslint-disable-line react-hooks/exhaustive-deps
  const myDuel = matchView?.match.my_question?.duel_id;
  useEffect(() => { rememberMyDuel(matchView?.game.id, myDuel); }, [matchView?.game.id, myDuel]);
  const [activeReveal, setActiveReveal] = useState(null);
  const [activeFinale, setActiveFinale] = useState(null);
  useEffect(() => {
    if (!reveal) { setActiveReveal(null); return; }
    recordMoment(scope, reveal);
    if (seenOnce('reveal:' + reveal.key)) setActiveReveal(reveal);
  }, [reveal?.key]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    if (!finale) { setActiveFinale(null); return; }
    if (seenOnce('finale:' + finale.key)) setActiveFinale(finale);
  }, [finale?.key]); // eslint-disable-line react-hooks/exhaustive-deps
  // 3, 2, 1 en el móvil a la vez que en la tele (La Gran Fiesta) y «¡YA!» cuando empieza un juego suelto.
  const goKey = !fiesta.view && (lying.view?.id ?? drawing.view?.id ?? quiz.view?.id ?? matchView?.game.id);
  const [go, setGo] = useState(null);
  // 3, 2, 1 de la tele al empezar un juego suelto: la tele avisa y el móvil cuenta a la vez.
  const [remoteCount, setRemoteCount] = useState(null);
  const lastRemote = useRef(0);
  useEffect(() => onRoomPing(payload => {
    if (payload.kind !== 'countdown') return;
    lastRemote.current = performance.now();
    setRemoteCount({ start: performance.now() - (Number(payload.elapsed) || 0), ms: Number(payload.elapsed) || 0 });
  }), []);
  useEffect(() => {
    if (!remoteCount) return undefined;
    const timer = setInterval(() => setRemoteCount(current => {
      if (!current) return null;
      const ms = performance.now() - current.start;
      return ms >= COUNTDOWN_MS ? null : { ...current, ms };
    }), 100);
    return () => clearInterval(timer);
  }, [remoteCount !== null]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    // Si el móvil ya ha hecho la cuenta atrás con la tele, no repite el «¡YA!» al llegar la partida.
    if (goKey && seenOnce('go:' + goKey) && performance.now() - lastRemote.current > 12000) setGo(goKey);
  }, [goKey]);
  useEffect(() => {
    if (!go) return undefined;
    const timer = setTimeout(() => setGo(null), 900);
    return () => clearTimeout(timer);
  }, [go]);
  const countdown = showFiesta && fiesta.view.phase === 'howto' ? <BigCountdown phone ms={fiesta.elapsed - HOWTO_COUNTDOWN_AT} />
    : remoteCount ? <BigCountdown phone ms={remoteCount.ms} />
    : go ? <BigCountdown phone ms={3100} /> : null;
  const myAwards = showFiesta ? (fiesta.view.awards ?? []).filter(award => award.players.includes(fiesta.view.me))
    .map(award => ({ title: AWARDS[award.award]?.title ?? award.award, icon: asset('fiesta', 'premio_' + award.award + '.png') })) : [];
  const show = <><ShowMoments reveal={activeReveal} finale={activeFinale && (finale ?? activeFinale)} me={showMe}
    lines={activeFinale ? highlights(scope) : []} awards={myAwards} />{countdown}</>;
  const reactions = <>{reactionBar}{helpMode && !helpEnded && <HowtoHelp key={helpMode} mode={helpMode} autoKey={helpAuto} forceClose={helpClose} />}{show}</>;
  if (showFiesta) return <><FiestaMobile fiesta={fiesta} />{reactions}</>;
  if(lying.view)return <><LieMobile key={lying.view.id} {...lying}/>{reactions}</>;
  if(drawing.view)return <><SketchMobile key={drawing.view.id} {...drawing}/>{reactions}</>;
  if(quiz.view)return <><QuizMobile {...quiz} playerId={quiz.view.me ?? player?.id ?? gameView?.me?.player_id}/>{reactions}</>;
  if (!connection || (endsRoom(error) && error.code !== 'PLAYER_EXPIRED')) {
    return <MobileStage><SessionPanel><h1>Entrada a la sala</h1>
      <p role="status">{error?.message ?? 'Preparando tu conexión…'}</p>
      {error && !['ROOM_NOT_FOUND', 'PLAYER_REMOVED'].includes(error.code) &&
        <button type="button" onClick={retry}>Reintentar</button>}
    </SessionPanel></MobileStage>;
  }
  if (gameView?.match) return <><PlayerMatchPanel view={gameView} client={connection.client}
    onRefresh={refreshGame} headingRef={confirmation} syncError={syncError} />{reactions}</>;

  if (gameView) return <MobileStage><WaitScreen player={chosenProfile} title="Partida iniciada" headingRef={confirmation}>
    {gameView.voting_demo ? <PlayerVotingPanel key={gameView.voting_demo.duel_id} view={gameView} client={connection.client} />
      : gameView.answer_demo ? <PlayerAnswer key={gameView.answer_demo.duel_id} view={gameView} client={connection.client} />
      : <p>Ronda a punto de empezar. Mira la pantalla.</p>}
    {syncError && <p role="status">{syncError.message}</p>}
  </WaitScreen>{countdown}</MobileStage>;

  if (player && !editing) return <MobileStage><WaitScreen player={player} headingRef={confirmation} detail="El anfitrión elige el siguiente juego." slowToggle>
    {syncError && <p role="status">{syncError.message}</p>}
    <button type="button" onClick={() => {
      setName(player.display_name);
      setAvatarId(player.avatar_id);
      setCharacterId(player.character_id ?? null);
      setError(null);
      setEditing(true);
    }}>Cambiar personaje</button>
  </WaitScreen>{countdown}</MobileStage>;

  return <MobileStage><JoinScreen name={name} editing={editing} error={error} busy={busy} onSubmit={enter}
    disabled={busy || (characterSelection && (!canChoose || Boolean(inventoryError)))}
    onName={value => { setName(value); if (error?.code === 'INVALID_NAME') setError(null); }}
    onCancel={() => setEditing(false)}>
    {characterSelection ? <>
      {inventory && <CharacterPicker inventory={inventory} characterId={characterId}
        onCharacter={id => { setCharacterId(id); setError(null); }} />}
      {!inventory && !inventoryError && <p role="status">Consultando personajes disponibles…</p>}
      {inventoryError && <p role="status">{inventoryError.message}</p>}
    </> : <fieldset>
      <legend>Elige tu avatar</legend>
      {AVATARS.map(option => <label key={option.id}>
        <input type="radio" name="avatar" value={option.id} checked={avatarId === option.id} onChange={() => {
          setAvatarId(option.id);
          if (error?.code === 'INVALID_AVATAR') setError(null);
        }} />{option.name}
      </label>)}
    </fieldset>}
  </JoinScreen></MobileStage>;
}
