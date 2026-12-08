import { CHARACTERS } from './catalog.js';
import { CharacterPortrait } from './CharacterPortrait.jsx';

export function CharacterPicker({ inventory, characterId, onCharacter }) {
  const reservations = new Map(inventory.reservations.map(item => [item.character_id, item]));
  const enabled = new Set(inventory.enabled);
  const available = CHARACTERS.filter(item => enabled.has(item.id));
  const hasAvailable = available.some(item => !reservations.has(item.id) || reservations.get(item.id).mine);
  return <fieldset className="character-picker">
    <legend>Elige tu personaje</legend>
    {!hasAvailable && <p role="status">No hay personajes disponibles en esta sala.</p>}
    <div className="character-grid">
      {available.map((item, index) => {
        const owner = reservations.get(item.id);
        const occupied = owner && !owner.mine;
        return <label key={item.id} aria-label={`${item.name || `Personaje ${index + 1}`}${occupied ? `, ocupado por ${owner.display_name}` : ''}`} className="character-option" data-occupied={Boolean(occupied)}>
          <input type="radio" name="character" value={item.id} checked={characterId === item.id}
            disabled={Boolean(occupied)} onChange={() => { onCharacter(item.id); }} />
          <CharacterPortrait profile={{ character_id: item.id }} />
          <small>{occupied ? owner.display_name : item.name}</small>
        </label>;
      })}
    </div>
  </fieldset>;
}
