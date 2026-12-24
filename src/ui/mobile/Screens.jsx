import { useEffect, useState } from 'react';
import { AnswerCard } from '../components/AnswerCard.jsx';
import { CharacterPortrait, PlayerPortrait } from '../components/CharacterPortrait.jsx';
import { selectableCharacters } from '../adapters/characters.js';
import styles from './mobile.module.css';
import { TextSizeToggle } from './TextSizeToggle.jsx';

const number = new Intl.NumberFormat('es-ES');

export function CharacterPicker({ inventory, characterId, onCharacter }) {
  const characters = selectableCharacters(inventory);
  const ownLegacy = inventory.reservations.find(item => item.mine && item.character_id === characterId &&
    !characters.some(character => character.serverId === characterId));
  return <fieldset>
    <legend>Elige tu personaje</legend>
    {ownLegacy && <p role="status">Conservas tu reserva actual hasta elegir otro personaje.</p>}
    <div className={styles.picker}>{characters.map(character => {
      const occupied = character.occupant && !character.occupant.mine;
      return <label key={character.id} className={styles.pick} data-occupied={Boolean(occupied)}>
        <input type="radio" name="character" value={character.serverId} checked={character.serverId === characterId}
          disabled={!character.enabled || Boolean(occupied)} onChange={() => onCharacter(character.serverId)} />
        <CharacterPortrait characterId={character.id} size={64} state={occupied ? 'occupied' : 'normal'} />
        <span>{occupied ? <>▣ <span>{character.occupant.display_name}</span></> : character.label}</span>
      </label>;
    })}</div>
    {!characters.some(character => character.enabled && (!character.occupant || character.occupant.mine)) &&
      <p role="status">Los personajes disponibles están ocupados.</p>}
  </fieldset>;
}

export function JoinScreen({ name, editing, error, onName, onSubmit, disabled, busy, onCancel, children }) {
  return <form className={styles.join} onSubmit={onSubmit}>
    <h1>{editing ? 'Edita tu perfil' : '¿Cómo te llamas?'}</h1>
    <label htmlFor="playerName">Tu nombre</label>
    <input id="playerName" name="playerName" value={name} onChange={event => onName(event.target.value)}
      maxLength={24} placeholder="Escribe tu nombre" autoComplete="nickname"
      aria-invalid={error?.code === 'INVALID_NAME'} aria-describedby={error ? 'entry-error' : undefined} />
    {error && <p id="entry-error" role="alert">{error.message}</p>}
    {children}
    <TextSizeToggle />
    <button className={styles.primary} type="submit" disabled={disabled}>
      {busy ? 'Conectando…' : editing ? 'Guardar perfil' : '¡A jugar!'}
    </button>
    {editing && <button className={styles.secondary} type="button" disabled={busy} onClick={onCancel}>Cancelar</button>}
  </form>;
}

// El «Modo abuelo» solo se puede cambiar antes de empezar (entrada y sala de espera), no a mitad de partida.
export function WaitScreen({ player, title = 'Mira la tele', detail, headingRef, children, slowToggle = false }) {
  return <section className={styles.wait}>
    <PlayerPortrait player={player} size={172} />
    <h1 id="player-confirm-title" ref={headingRef} tabIndex={-1}>{title}</h1>
    {detail && <p>{detail}</p>}
    {children}
    {slowToggle && <TextSizeToggle />}
  </section>;
}

export function WriteScreen({ question, drafts, open, paused, ready, busy, error, onDraft, onSubmit,
  max = 200, placeholder = 'Escribe algo divertido…', label = 'Tu respuesta', submitLabel = '¡Enviar!' }) {
  return <form className={styles.write} onSubmit={onSubmit}>
    <h2 className={styles.question}>{question}</h2>
    {drafts.map((draft, index) => <div key={index} className={styles.field}>
      <label htmlFor={`match-answer-${index}`}>{drafts.length === 3 ? `Remate ${index + 1}` : label}</label>
      <textarea id={`match-answer-${index}`} value={draft} placeholder={placeholder}
        maxLength={max} rows={drafts.length === 3 ? 2 : 4} readOnly={!open || busy}
        aria-describedby={`match-count-${index}`} onChange={event => onDraft(index, event.target.value)} />
      <small id={`match-count-${index}`}>{draft.length}/{max}</small>
    </div>)}
    {error && <p role="status">{error.message}</p>}
    <div className={styles.dock}>
      {!open && <span role="status">{paused ? 'La partida está en pausa.' : 'Se acabó el tiempo.'}</span>}
      <button className={styles.primary} disabled={!ready}>
        {busy ? 'Enviando…' : drafts.length === 3 ? '¡Enviar los tres!' : submitLabel}
      </button>
    </div>
  </form>;
}

export function VoteScreen({ duel, phase, open, busy, vote, error, onVote, player }) {
  const voting = phase === 'voting';
  // Mientras la tele lee las respuestas, el móvil avisa de que aún no se vota (antes parecía que ya se podía y
  // había quien tocaba y creía haber votado). Al abrirse la votación, vibra y lo dice bien grande.
  const reading = ['question', 'option_a', 'option_b'].includes(phase);
  const [early, setEarly] = useState(false);
  useEffect(() => {
    if (voting && duel.can_vote && !vote) { try { navigator.vibrate?.([90, 60, 90]); } catch { /* sin vibración */ } }
  }, [voting]); // eslint-disable-line react-hooks/exhaustive-deps
  if (voting && !duel.can_vote && !vote) return <WaitScreen player={player} title="Mira la tele"
    detail={duel.can_vote === false ? 'Si es tu duelo, votan los demás.' : undefined} />;
  return <section className={styles.vote} data-phase={phase} onClick={reading ? () => setEarly(true) : undefined}>
    {reading && <strong className={styles.voteSoon} role="status">{early ? '¡Aún no! Espera a que se abra la votación' : 'Lee las respuestas… en nada votas'}</strong>}
    {voting && duel.can_vote && !vote && <strong className={styles.voteNow} role="status">¡Vota ahora! Toca la que más te guste</strong>}
    <h2 className={styles.question}>{duel.question}</h2>
    {['A', 'B'].map(side => {
      const option = duel.options.find(entry => entry.option === side);
      if (!option) return null;
      const result = phase === 'reveal';
      const won = result && duel.winner === side;
      const lines = option.lines?.length ? option.lines : null;
      const locked = !open || busy || Boolean(vote);
      const select = () => { navigator.vibrate?.(30); onVote(side); };
      return <div key={side} className={styles.answer}>
        <AnswerCard variant="bocadillo" side={side} text={lines ?? option.text ?? 'Sin respuesta'}
          state={result && duel.winner && !won ? 'loser' : 'normal'} winner={won}
          selected={vote === side} disabled={locked}
          onSelect={voting ? select : undefined} />
        {result && <p>{option.author_name} · {option.votes ?? 0} votos{option.is_house ? '' : ` · ${number.format(option.points ?? 0)} puntos`}</p>}
      </div>;
    })}
    {vote && <strong role="status">¡Voto enviado!</strong>}
    {error && <p role="alert">{error.message}</p>}
  </section>;
}

export function MyResultScreen({ ranking, participants, playerId, final }) {
  const row = ranking.find(entry => entry.player_id === playerId);
  if (!row) return null;
  const profile = participants.find(player => player.player_id === playerId);
  const shared = ranking.some(entry => entry.rank === row.rank && entry.player_id !== playerId);
  return <section className={styles.result}>
    <PlayerPortrait player={{ ...profile, ...row }} size={165} />
    <h2>{row.rank}.º {final && row.rank === 1 ? ' · ¡Has ganado!' : ''}</h2>
    {shared && <p>Puesto compartido</p>}
    <strong>{number.format(row.points)} puntos</strong>
  </section>;
}

export function EndScreen({ children }) {
  return <section className={styles.end}>{children}</section>;
}
