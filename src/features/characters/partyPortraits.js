const portraits = {
  alba: ['01_tosti', 'Tosti'],
  basilio: ['02_plic', 'Plic'],
  cecilia: ['03_porcio', 'Porcio'],
  dario: ['04_bu', 'Bú'],
  elvira: ['05_pincho', 'Pincho'],
  fede: ['06_yema', 'Yema'],
  gala: ['07_nimbo', 'Nimbo'],
  hugo: ['08_uni', 'Uni'],
  ines: ['09_estela', 'Estela'],
  jano: ['10_lunita', 'Lunita'],
  kira: ['11_dona', 'Dona'],
  lolo: ['12_seta', 'Seta'],
  mara: ['13_dadin', 'Dadín'],
  nico: ['14_chispa', 'Chispa'],
  olga: ['15_calce', 'Calce'],
  paco: ['16_burbu', 'Burbu'],
  quime: ['17_pina', 'Piña'],
  rita: ['18_bip', 'Bip'],
  siro: ['19_cohetin', 'Cohetín'],
  tina: ['20_polo', 'Polo'],
};

export function partyPortrait(id) {
  return Object.hasOwn(portraits, id) ? portraits[id] : undefined;
}
