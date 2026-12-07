import { useState } from 'react';
import { RotateCcw, RotateCw } from 'lucide-react';
import { ACCESSORIES, CHARACTERS, CHARACTER_BY_ID } from './catalog.js';
import { CharacterPortrait } from './CharacterPortrait.jsx';

export function CharacterPicker({ inventory, characterId, accessoryId, onCharacter, onAccessory }) {
  const [angle, setAngle] = useState(0);
  const character = CHARACTER_BY_ID.get(characterId);
  const reservations = new Map(inventory.reservations.map(item => [item.character_id, item]));
  const enabled = new Set(inventory.enabled);
  const available = CHARACTERS.filter(item => enabled.has(item.id));
  const owned = reservations.get(characterId);
  const hasAvailable = available.some(item => !reservations.has(item.id) || reservations.get(item.id).mine);
  return <fieldset className="character-picker">
    <legend>Elige tu personaje</legend>
    <p className="character-note">Retratos provisionales</p>
    {!hasAvailable && <p role="status">No hay personajes disponibles en esta sala.</p>}
    <div className="character-preview">
      <button type="button" className="icon-button" disabled={!character} aria-label="Girar a la izquierda"
        onClick={() => setAngle(current => Math.max(-35, current - 12))}><RotateCcw aria-hidden="true" size={19} /></button>
      <div className="character-turn" style={{ '--turn': angle + 'deg' }}>
        {character ? <CharacterPortrait key={characterId} profile={{ character_id: characterId, accessory_id: accessoryId }} pose="greet" /> : <p>Selecciona un personaje</p>}
      </div>
      <button type="button" className="icon-button" disabled={!character} aria-label="Girar a la derecha"
        onClick={() => setAngle(current => Math.min(35, current + 12))}><RotateCw aria-hidden="true" size={19} /></button>
      {character && <strong>{character.name}{owned && !owned.mine ? ' · Ocupado' : ''}</strong>}
    </div>
    <div className="character-grid">
      {available.map(item => {
        const owner = reservations.get(item.id);
        const occupied = owner && !owner.mine;
        return <label key={item.id} className="character-option" data-occupied={Boolean(occupied)}>
          <input type="radio" name="character" value={item.id} checked={characterId === item.id}
            disabled={Boolean(occupied)} onChange={() => { setAngle(0); onCharacter(item.id); }} />
          <CharacterPortrait profile={{ character_id: item.id }} />
          <strong>{item.name}</strong>
          <small>{occupied ? `Ocupado por ${owner.display_name}` : characterId === item.id ? 'Seleccionado' : owner ? 'Tu reserva' : 'Disponible'}</small>
        </label>;
      })}
    </div>
    <div className="character-accessory">
      <label htmlFor="character-accessory">Accesorio</label>
      <select id="character-accessory" value={accessoryId} disabled={!character} onChange={event => onAccessory(event.target.value)}>
        {ACCESSORIES.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}
      </select>
    </div>
  </fieldset>;
}
