import test from 'node:test';
import assert from 'node:assert/strict';
import { CHARACTERS, ACCESSORIES, CHARACTER_BY_ID } from '../src/features/characters/catalog.js';
import { arenaSeats } from '../src/features/lobby/arenaSeats.js';

test('3D stage can give each of 25 seats a unique authored character',()=>{
  assert.equal(CHARACTERS.length,25);
  assert.equal(new Set(CHARACTERS.map(x=>x.id)).size,25);
  assert.equal(CHARACTER_BY_ID.size,25);
  const profiles=CHARACTERS.map((x,i)=>({
    id:`player-${i}`,seat_number:i+1,character_id:x.id,accessory_id:'none',
  }));
  const mapped=arenaSeats(profiles);
  assert.equal(new Set(mapped.map(x=>x.player.character_id)).size,25);
});

test('each 3D style has valid volume colors and geometric parts',()=>{
  const keys=['skin','hairColor','outfit'];
  for(const person of CHARACTERS){
    for(const key of keys)assert.match(person[key],/^#[0-9a-f]{6}$/i);
    assert.ok(['visor','tuft','bob','curl','bun','sweep','puffs','bald','long'].includes(person.hair));
    assert.ok(['square','round','tall'].includes(person.face));
    assert.ok(['grin','smirk','laugh','gasp'].includes(person.expression));
  }
});

test('all supported accessories remain available on 3D characters',()=>{
  assert.deepEqual(ACCESSORIES.map(x=>x.id),['none','glasses','hat','crown','bow']);
});
