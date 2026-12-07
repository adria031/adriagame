import { ACCESSORIES, CHARACTERS } from './catalog.js';
import { CharacterPortrait } from './CharacterPortrait.jsx';

export function CharacterPicker({ inventory, characterId, accessoryId, onCharacter, onAccessory }) {
  const character = CHARACTERS.find(item => item.id === characterId);
  const reservations = new Map(inventory.reservations.map(item => [item.character_id, item]));
  const enabled = new Set(inventory.enabled);
  const available = CHARACTERS.filter(item => enabled.has(item.id));
  const hasAvailable = available.some(item => !reservations.has(item.id) || reservations.get(item.id).mine);
  return <fieldset className="character-picker">
    <legend>Elige tu personaje</legend>
    {!hasAvailable && <p role="status">No hay personajes disponibles en esta sala.</p>}
    <div className="character-grid">
      {available.map(item => {
        const owner = reservations.get(item.id);
        const occupied = owner && !owner.mine;
        return <label key={item.id} className="character-option" data-occupied={Boolean(occupied)}>
          <input type="radio" name="character" value={item.id} checked={characterId === item.id}
            disabled={Boolean(occupied)} onChange={() => { onCharacter(item.id); }} />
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
