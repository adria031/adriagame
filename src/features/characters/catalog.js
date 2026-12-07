// Stable ids shared with the server catalog. These designs are provisional portraits.
export const CHARACTERS = [
  ['alba', 'Alba Truenos', 'visor', '#ab6e55', '#38263a', '#b69de7', 'square', 'grin'],
  ['basilio', 'Basilio Brillo', 'tuft', '#f0b690', '#7d4237', '#78b6b0', 'round', 'smirk'],
  ['cecilia', 'Cecilia Centella', 'bob', '#925543', '#321b32', '#e897b6', 'tall', 'laugh'],
  ['dario', 'Darío Despiste', 'curl', '#e5a181', '#c26643', '#9cafd7', 'square', 'gasp'],
  ['elvira', 'Elvira Estrépito', 'bun', '#d28c65', '#564092', '#a8cf9b', 'round', 'smirk'],
  ['fede', 'Fede Fanfarria', 'sweep', '#764334', '#2d2332', '#eaaa73', 'tall', 'grin'],
  ['gala', 'Gala Girasol', 'puffs', '#f3bd9e', '#e8974d', '#a495d9', 'round', 'gasp'],
  ['hugo', 'Hugo Humo', 'bald', '#bd795c', '#5a3e4d', '#9ac2dc', 'square', 'laugh'],
  ['ines', 'Inés Infinita', 'long', '#e1a879', '#3d2547', '#e49788', 'tall', 'grin'],
  ['jano', 'Jano Jolgorio', 'visor', '#98604a', '#57392d', '#a2c6e1', 'round', 'laugh'],
  ['kira', 'Kira Kermés', 'tuft', '#efbeaa', '#cd695f', '#91bca3', 'tall', 'smirk'],
  ['lolo', 'Lolo Lío', 'bob', '#b77355', '#6c425c', '#eec079', 'square', 'grin'],
  ['mara', 'Mara Matraca', 'curl', '#c68968', '#543b32', '#bc9bd8', 'round', 'laugh'],
  ['nico', 'Nico Niebla', 'bun', '#995c45', '#272031', '#dd8aa1', 'tall', 'gasp'],
  ['olga', 'Olga Órbita', 'sweep', '#f0b39b', '#816299', '#79bdbd', 'square', 'smirk'],
  ['paco', 'Paco Patatús', 'puffs', '#80513f', '#452c29', '#d9ac71', 'tall', 'grin'],
  ['quime', 'Quime Quimera', 'bald', '#eca878', '#944b37', '#e1a1b9', 'round', 'gasp'],
  ['rita', 'Rita Rebote', 'long', '#b66b4b', '#7f4b39', '#9ca7dc', 'square', 'laugh'],
  ['siro', 'Siro Sobresalto', 'visor', '#e6ae86', '#2d243e', '#9dc993', 'tall', 'smirk'],
  ['tina', 'Tina Torbellino', 'tuft', '#ac6d58', '#714458', '#e5b291', 'round', 'grin'],
  ['ulises', 'Ulises Ukelele', 'bob', '#c78165', '#ac563e', '#8dcad1', 'tall', 'gasp'],
  ['vera', 'Vera Vértigo', 'curl', '#e8b993', '#453053', '#d39ad1', 'square', 'laugh'],
  ['wanda', 'Wanda Wasabi', 'bun', '#91543d', '#2c1f2c', '#b4c87c', 'round', 'gasp'],
  ['ximena', 'Ximena Xilófono', 'sweep', '#d58b70', '#65404e', '#9cb2ea', 'round', 'grin'],
  ['yago', 'Yago Yetiforme', 'puffs', '#e5aa83', '#5b3e31', '#d69094', 'square', 'smirk'],
].map(([id, name, hair, skin, hairColor, outfit, face, expression]) =>
  ({ id, name, hair, skin, hairColor, outfit, face, expression }));

export const ACCESSORIES = [
  { id: 'none', name: 'Sin accesorio' },
  { id: 'glasses', name: 'Gafas redondas' },
  { id: 'hat', name: 'Sombrero de gala' },
  { id: 'crown', name: 'Corona de cartón' },
  { id: 'bow', name: 'Pajarita gigante' },
];

export const CHARACTER_BY_ID = new Map(CHARACTERS.map(character => [character.id, character]));
