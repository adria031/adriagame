import { useState } from 'react';
import { Check, ChevronLeft, Sparkles } from 'lucide-react';
import { useParams } from 'react-router-dom';
import { AVATARS, Avatar } from '../lobby/avatars.jsx';
import { Brand } from '../lobby/Brand.jsx';
import { isSessionCode } from '../lobby/session.js';

function readPlayer(code) {
  try {
    const player = JSON.parse(sessionStorage.getItem('adria-game:demo-player:' + code));
    if (typeof player?.name === 'string' && AVATARS.some(({ id }) => id === player.avatarId)) return player;
  } catch {
    // A blocked storage API does not prevent the mobile demo.
  }
  return null;
}

export function PlayerEntry() {
  const { code } = useParams();
  return <main className="mobile-shell">
    <header className="mobile-header"><Brand /><span className="demo-tag"><i /> DEMO LOCAL</span></header>
    {isSessionCode(code) ? <EntryForm key={code} code={code} /> : (
      <section className="player-panel"><h1>Sesión inválida</h1><p>Escanea de nuevo el QR de la televisión.</p></section>
    )}
  </main>;
}

function EntryForm({ code }) {
  const [player, setPlayer] = useState(() => readPlayer(code));
  const [name, setName] = useState(player?.name ?? '');
  const [avatarId, setAvatarId] = useState(player?.avatarId ?? AVATARS[0].id);
  const [error, setError] = useState('');
  const avatar = AVATARS.find(({ id }) => id === avatarId);

  function enter(event) {
    event.preventDefault();
    if (!name.trim()) {
      setError('Escribe tu nombre para continuar.');
      event.currentTarget.elements.namedItem('playerName').focus();
      return;
    }
    const next = { name: name.trim(), avatarId };
    try {
      sessionStorage.setItem('adria-game:demo-player:' + code, JSON.stringify(next));
    } catch {
      // The confirmation remains available until this page is closed.
    }
    setPlayer(next);
  }

  const preview = <div className="player-portrait" style={{ '--avatar-bg': avatar.bg }}><Avatar avatar={avatar} /></div>;

  if (player) return (
    <section className="player-panel player-confirmation" aria-labelledby="player-confirm-title">
      <span className="checkmark"><Check aria-hidden="true" size={23} /></span>
      {preview}
      <h1 id="player-confirm-title">¡Estás dentro, {player.name}!</h1>
      <p>En espera de que comience la partida.</p>
      <p className="demo-note">Confirmación de demostración. Tu avatar solo aparece en este móvil.</p>
      <button className="button button-secondary" type="button" onClick={() => setPlayer(null)}><ChevronLeft size={18} aria-hidden="true" /> Editar mi perfil</button>
    </section>
  );

  return (
    <form className="player-panel" onSubmit={enter} aria-labelledby="welcome-title">
      <h1 id="welcome-title">¡Entra en la fiesta!</h1>
      <p>Elige quién sale hoy al plató.</p>
      {preview}
      <label htmlFor="playerName">Tu nombre</label>
      <input id="playerName" name="playerName" value={name} onChange={(event) => { setName(event.target.value); setError(''); }} maxLength={24} placeholder="Escribe tu nombre" autoComplete="nickname" aria-invalid={Boolean(error)} aria-describedby={error ? 'name-error' : undefined} />
      {error && <p className="field-error" id="name-error" role="alert">{error}</p>}
      <fieldset className="avatar-picker">
        <legend>Elige tu avatar</legend>
        <div className="avatar-options">
          {AVATARS.map((option) => (
            <label key={option.id} className="avatar-option" style={{ '--avatar-bg': option.bg }}>
              <input type="radio" name="avatar" value={option.id} checked={avatarId === option.id} onChange={() => setAvatarId(option.id)} />
              <span><Avatar avatar={option} /><strong>{option.name}</strong></span>
            </label>
          ))}
        </div>
      </fieldset>
      <button className="button button-primary player-submit" type="submit">¡Entrar en la fiesta! <Sparkles size={19} aria-hidden="true" /></button>
      <p className="demo-note">Sesión {code} · La selección se guarda en este móvil.</p>
    </form>
  );
}
