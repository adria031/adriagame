export const CHARACTERS_UI = [
  ['01_tosti','alba','Tosti'], ['02_plic','basilio','Plic'], ['03_porcio','cecilia','Porcio'],
  ['04_bu','dario','Bú'], ['05_pincho','elvira','Pincho'], ['06_yema','fede','Yema'],
  ['07_nimbo','gala','Nimbo'], ['08_uni','hugo','Uni'], ['09_estela','ines','Estela'],
  ['10_lunita','jano','Lunita'], ['11_dona','kira','Dona'], ['12_seta','lolo','Seta'],
  ['13_dadin','mara','Dadín'], ['14_chispa','nico','Chispa'], ['15_calce','olga','Calce'],
  ['16_burbu','paco','Burbu'], ['17_pina','quime','Piña'], ['18_bip','rita','Bip'],
  ['19_cohetin','siro','Cohetín'], ['20_polo','tina','Polo'],
].map(([id, serverId, label]) => ({ id, serverId, label }));

export const LEGACY_CHARACTER_MAP = {
  ulises: '18_bip',
  vera: '09_estela',
  wanda: '16_burbu',
  ximena: '14_chispa',
  yago: '20_polo',
};

export function portraitId(id) {
  return CHARACTERS_UI.find(character => character.id === id || character.serverId === id)?.id ??
    (Object.hasOwn(LEGACY_CHARACTER_MAP, id) ? LEGACY_CHARACTER_MAP[id] : undefined);
}

export function selectableCharacters(inventory) {
  const reservations = new Map(inventory.reservations.map(item => [item.character_id, item]));
  return CHARACTERS_UI.map(character => ({
    ...character,
    enabled: inventory.enabled.includes(character.serverId),
    occupant: reservations.get(character.serverId),
  }));
}
