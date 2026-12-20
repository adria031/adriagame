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

  if (showFiesta) return <FiestaMobile fiesta={fiesta} />;
  if(lying.view)return <LieMobile key={lying.view.id} {...lying}/>;
  if(drawing.view)return <SketchMobile key={drawing.view.id} {...drawing}/>;
  if(quiz.view)return <QuizMobile {...quiz} playerId={quiz.view.me ?? player?.id ?? gameView?.me?.player_id}/>;
  if (!connection || (endsRoom(error) && error.code !== 'PLAYER_EXPIRED')) {
    return <MobileStage><SessionPanel><h1>Entrada a la sala</h1>
      <p role="status">{error?.message ?? 'Preparando tu conexión…'}</p>
      {error && !['ROOM_NOT_FOUND', 'PLAYER_REMOVED'].includes(error.code) &&
        <button type="button" onClick={retry}>Reintentar</button>}
    </SessionPanel></MobileStage>;
  }
  if (gameView?.match) return <PlayerMatchPanel view={gameView} client={connection.client}
    onRefresh={refreshGame} headingRef={confirmation} syncError={syncError} />;

  if (gameView) return <MobileStage><WaitScreen player={chosenProfile} title="Partida iniciada" headingRef={confirmation}>
    {gameView.voting_demo ? <PlayerVotingPanel key={gameView.voting_demo.duel_id} view={gameView} client={connection.client} />
      : gameView.answer_demo ? <PlayerAnswer key={gameView.answer_demo.duel_id} view={gameView} client={connection.client} />
      : <p>Ronda a punto de empezar. Mira la pantalla.</p>}
    {syncError && <p role="status">{syncError.message}</p>}
  </WaitScreen></MobileStage>;

  if (player && !editing) return <MobileStage><WaitScreen player={player} headingRef={confirmation} detail="El anfitrión elige el siguiente juego.">
    {syncError && <p role="status">{syncError.message}</p>}
    <button type="button" onClick={() => {
      setName(player.display_name);
      setAvatarId(player.avatar_id);
      setCharacterId(player.character_id ?? null);
      setError(null);
      setEditing(true);
    }}>Cambiar personaje</button>
  </WaitScreen></MobileStage>;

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
