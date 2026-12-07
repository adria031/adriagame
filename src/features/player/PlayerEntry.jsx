import { useEffect, useRef, useState } from 'react';
import { Check, ChevronLeft, Sparkles } from 'lucide-react';
import { useParams } from 'react-router-dom';
import { endsRoom, LobbyError, lobbyClient, roomRpc } from '../../lib/supabase/lobby.js';
import { AdultNotice } from '../answers/AdultNotice.jsx';
import { PlayerVotingPanel } from '../voting/VotingPanels.jsx';
import { PlayerMatchPanel } from '../match/MatchPanels.jsx';
import { latestGameView } from '../match/matchSession.js';
import { PlayerAnswer } from '../answers/PlayerAnswer.jsx';
import { CharacterPicker } from '../characters/CharacterPicker.jsx';
import { CharacterPortrait } from '../characters/CharacterPortrait.jsx';
import { AVATARS, Avatar } from '../lobby/avatars.jsx';
import { Brand } from '../lobby/Brand.jsx';
import { readPlayerGame, readPlayerRoom } from '../lobby/gameSession.js';
import { isSessionCode } from '../lobby/session.js';
import { useRoomSync } from '../lobby/useRoomSync.js';
import './arcadeController.css';
import './gameController.css';

export function PlayerEntry() {
  const { code } = useParams();
  return <main className="mobile-shell arcade-controller">
    <header className="mobile-header"><Brand /></header>
    {isSessionCode(code) ? <EntryForm key={code} code={code} /> : (
      <section className="player-panel"><h1>Sesión inválida</h1><p>Escanea de nuevo el QR de la televisión.</p></section>
    )}
  </main>;
}

const ADULT_ACK_KEY = 'adria-game:adult-content';

function readAdultAcknowledgment() {
  try {
    return localStorage.getItem(ADULT_ACK_KEY) === 'accepted';
  } catch {
    return false;
  }
}

function EntryForm({ code }) {
  const [adultAccepted, setAdultAccepted] = useState(readAdultAcknowledgment);
  const [attempt, setAttempt] = useState(0);
  const [connection, setConnection] = useState(null);
  const [joined, setJoined] = useState(null);
  const [player, setPlayer] = useState(null);
  const [gameView, setGameView] = useState(null);
  const [editing, setEditing] = useState(false);
  const [name, setName] = useState('');
  const [avatarId, setAvatarId] = useState(AVATARS[0].id);
  const [characterId, setCharacterId] = useState(null);
  const [accessoryId, setAccessoryId] = useState('none');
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
  const avatar = AVATARS.find(({ id }) => id === (gameView?.me.avatar_id ?? (player && !editing ? player.avatar_id : avatarId))) ?? AVATARS[0];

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
        setAccessoryId(existing.accessory_id ?? 'none');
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

  useRoomSync(joined, {
    interval: 30000,
    read: async (client) => gameView
      ? { gameView: await readPlayerGame(client, code, Boolean(gameView.match)) }
      : readPlayerRoom(client, code),
    heartbeat: (client, id) => roomRpc(client, 'heartbeat_player', { p_room_id: id }),
    onData: ({ player: record, gameView: view }) => {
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
      setPlayer(record);
      setSyncError(null);
    },
    onError: handleSyncError,
  });

  async function refreshGame() {
    try {
      showGame(await readPlayerGame(connection.client, code, Boolean(gameView.match)));
    } catch (failure) {
      handleSyncError(failure);
    }
  }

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

  function acknowledgeAdultContent(accepted) {
    setAdultAccepted(accepted);
    try {
      if (accepted) localStorage.setItem(ADULT_ACK_KEY, 'accepted');
      else localStorage.removeItem(ADULT_ACK_KEY);
    } catch {
      // The confirmation remains available on this screen without storage.
    }
  }

  async function enter(event) {
    event.preventDefault();
    if (!connection || submission.current || (!editing && !adultAccepted) ||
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

  const preview = <div className="player-portrait" style={{ '--avatar-bg': avatar.bg }}>
    {chosenProfile?.character_id ? <CharacterPortrait profile={chosenProfile} /> : <Avatar avatar={avatar} />}
  </div>;

  if (!connection || (endsRoom(error) && error.code !== 'PLAYER_EXPIRED')) {
    return <section className="player-panel"><h1>Entrada a la sala</h1>
      <p role="status">{error?.message ?? 'Preparando tu conexión…'}</p>
      {error && !['ROOM_NOT_FOUND', 'ROOM_CLOSED', 'PLAYER_REMOVED'].includes(error.code) &&
        <button className="button button-secondary player-submit" type="button" onClick={retry}>Reintentar</button>}
    </section>;
  }

  if (gameView?.match && adultAccepted) return (
    <section className="player-match" aria-labelledby="player-game-title">
      <PlayerMatchPanel view={gameView} client={connection.client} onRefresh={refreshGame}
        headingRef={confirmation} syncError={syncError} />
    </section>
  );

  if (gameView) return (
    <section className="player-panel player-confirmation" aria-labelledby="player-game-title">
      {preview}
      <h1 id="player-game-title" ref={confirmation} tabIndex={-1}>Partida iniciada</h1>
      <p>{gameView.me.display_name} · Ronda {gameView.game.round_number}{gameView.match && '/3'}</p>
      {!adultAccepted ? <AdultNotice accepted={adultAccepted} onChange={acknowledgeAdultContent} />
        : gameView.voting_demo ? <PlayerVotingPanel key={gameView.voting_demo.duel_id} view={gameView} client={connection.client} />
        : gameView.answer_demo ? <PlayerAnswer key={gameView.answer_demo.duel_id} view={gameView} client={connection.client} />
        : <p>Ronda a punto de empezar. Mira el plató.</p>}
      {syncError && <p className="field-error" role="status">{syncError.message}</p>}
    </section>
  );

  if (player && !editing) return (
    <section className="player-panel player-confirmation" aria-labelledby="player-confirm-title">
      <span className="checkmark"><Check aria-hidden="true" size={23} /></span>
      {preview}
      <h1 id="player-confirm-title" ref={confirmation} tabIndex={-1}>¡Estás en el plató, {player.display_name}!</h1>
      <p>En espera de que comience la partida.</p>
      {syncError && <p className="field-error" role="status">{syncError.message}</p>}
      <button className="button button-secondary" type="button" onClick={() => {
        setName(player.display_name);
        setAvatarId(player.avatar_id);
        setCharacterId(player.character_id ?? null);
        setAccessoryId(player.accessory_id ?? 'none');
        setError(null);
        setEditing(true);
      }}><ChevronLeft size={18} aria-hidden="true" /> Editar mi perfil</button>
    </section>
  );

  return (
    <form className="player-panel" onSubmit={enter} aria-labelledby="welcome-title">
      <h1 id="welcome-title">{editing ? 'Edita tu perfil' : '¡Entra en la fiesta!'}</h1>
      <p>Elige quién sale hoy al plató.</p>
      {!editing && <AdultNotice accepted={adultAccepted} onChange={acknowledgeAdultContent} />}
      {!characterSelection && preview}
      <label htmlFor="playerName">Tu nombre</label>
      <input id="playerName" name="playerName" value={name} onChange={(event) => {
        setName(event.target.value);
        if (error?.code === 'INVALID_NAME') setError(null);
      }} maxLength={24} placeholder="Escribe tu nombre" autoComplete="nickname" aria-invalid={error?.code === 'INVALID_NAME'} aria-describedby={error?.code === 'INVALID_NAME' ? 'entry-error' : undefined} />
      {error && <p className="field-error" id="entry-error" role="alert">{error.message}</p>}
      {characterSelection ? <>
        {inventory && <CharacterPicker inventory={inventory} characterId={characterId} accessoryId={accessoryId}
          onCharacter={id => { setCharacterId(id); setError(null); }}
          onAccessory={setAccessoryId} />}
        {!inventory && !inventoryError && <p role="status">Consultando personajes disponibles…</p>}
        {inventoryError && <p role="status">{inventoryError.message}</p>}
      </> : <fieldset className="avatar-picker">
        <legend>Elige tu avatar</legend>
        <div className="avatar-options">
          {AVATARS.map((option) => (
            <label key={option.id} className="avatar-option" style={{ '--avatar-bg': option.bg }}>
              <input type="radio" name="avatar" value={option.id} checked={avatarId === option.id} onChange={() => {
                setAvatarId(option.id);
                if (error?.code === 'INVALID_AVATAR') setError(null);
              }} />
              <span><Avatar avatar={option} /><strong>{option.name}</strong></span>
            </label>
          ))}
        </div>
      </fieldset>}
      <button className="button button-primary player-submit" type="submit"
        disabled={busy || (!editing && !adultAccepted) || (characterSelection && (!canChoose || Boolean(inventoryError)))}>
        {busy ? 'Conectando…' : editing ? 'Guardar perfil' : '¡Entrar en la fiesta!'} <Sparkles size={19} aria-hidden="true" />
      </button>
      {editing && <button className="button button-secondary player-submit" type="button" disabled={busy} onClick={() => setEditing(false)}>Cancelar</button>}
      <p className="demo-note">Sesión {code}</p>
    </form>
  );
}
