/**
 * Twenty-five original tiny cardboard-like creatures.
 * Keep Supabase's existing stable character IDs; the old human-looking
 * catalog is retained only for compatibility with historical profiles.
 * Each creature is a head/shape with eyes and a mouth, NEVER a body.
 */
const forms = ['blob','square','teardrop','pebble','star','wedge','hex','cloud','leaf','bean','diamond','moon','triangle'];
const pigments = ['#d3b8f5','#c1e9d8','#ffccc2','#f6badb','#c0d2f3','#ffe4ad','#b4dedb','#e2c7ee','#d7ecb0','#edbee3'];
export function creatureFor(characterId) {
  const id = typeof characterId === 'string' ? characterId : '';
  let hash = 0;
  for(let i=0;i<id.length;i++) hash = (Math.imul(hash,33) + id.charCodeAt(i)) >>> 0;
  return {
    form: forms[hash % forms.length],
    color: pigments[Math.floor(hash/forms.length) % pigments.length],
    eyes: (hash % 7 === 0) ? 3 : 2,
    mood: ['smile','smirk','grin','surprise','sleepy'][Math.floor(hash/13) % 5],
    tilt: ((hash % 9) - 4) * 1.6,
  };
}
export const CREATURE_FORMS = Object.freeze([...forms]);
export const CREATURE_COLORS = Object.freeze([...pigments]);
