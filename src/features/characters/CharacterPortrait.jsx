import { useState } from 'react';
import { partyMediaUrl } from '../partyMedia/PartyMedia.jsx';
import { partyPortrait } from './partyPortraits.js';

export function CharacterPortrait({ profile, pose = 'idle' }) {
  const id = profile?.character_id;
  const portrait = partyPortrait(id);
  const source = portrait && partyMediaUrl(`personajes/${portrait[0]}.png`);
  const [unavailable, setUnavailable] = useState(null);

  if (source && source !== unavailable) {
    return <img className="character-art" data-pose={pose} src={source} alt=""
      decoding="async" onError={() => setUnavailable(source)} />;
  }
  const initial = profile?.display_name?.trim().charAt(0).toLocaleUpperCase('es');
  return initial ? <span className="character-initial" aria-hidden="true">{initial}</span> : null;
}
