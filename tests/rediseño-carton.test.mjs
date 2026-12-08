import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { createServer } from 'vite';
import { CHARACTERS } from '../src/features/characters/catalog.js';
import { CREATURE_FORMS, creatureFor } from '../src/features/characters/creatures.js';
import { NARRATOR_LINES, narratorLine, narratorCueKey } from '../src/features/lobby/narratorLines.js';

test('25 personajes usan formas sencillas y colores pastel estables',()=>{
  assert.equal(CHARACTERS.length,25);
  const combinations=new Set();
  for(const person of CHARACTERS){
    const c=creatureFor(person.id);
    assert(CREATURE_FORMS.includes(c.form));
    assert.match(c.color,/^#[0-9a-f]{6}$/i);
    assert([2,3].includes(c.eyes));
    assert.deepEqual(creatureFor(person.id),c);
    combinations.add([c.form,c.color,c.eyes,c.mood].join(':'));
  }
  assert(combinations.size>=23);
});
test('narrador único da instrucciones para cada momento con una voz sin nombres de presentadores',()=>{
  for(const scene of ['lobby','intro','answering','question','voting','reveal','scoreboard','tiebreak','podium','postgame']){
    assert(narratorLine(scene)?.trim().length, `Falta la locución de ${scene}`);
    assert(!/Bruno|Vera|Vega|presentador/i.test(narratorLine(scene)));
  }
  assert.equal(narratorLine('nonsense'),null);
  assert.notEqual(narratorCueKey({gameId:'g',scene:'voting',round:1,turn:1}),
    narratorCueKey({gameId:'g',scene:'voting',round:1,turn:2}));
  assert.equal(narratorCueKey({scene:'lobby'}),null);
  assert(Object.keys(NARRATOR_LINES).length>=10);
});
test('los retratos PNG y las caras de reserva se renderizan en TV y móvil',async()=>{
  const vite=await createServer({server:{middlewareMode:true},appType:'custom',logLevel:'error'});
  try{
    const {CharacterPortrait}=await vite.ssrLoadModule('/src/features/characters/CharacterPortrait.jsx');
    const {GameAudience}=await vite.ssrLoadModule('/src/features/lobby/GameAudience.jsx');
    const profile={character_id:'alba',accessory_id:'glasses',display_name:'Uno',id:'p1'};
    const svg=renderToStaticMarkup(React.createElement(CharacterPortrait,{profile,pose:'victory'}));
    assert.match(svg,/character-art/);
    assert.match(svg,/personajes\/01_tosti\.png/);
    const fallback = renderToStaticMarkup(React.createElement(CharacterPortrait, {profile: {character_id: 'ulises', display_name: 'Ulises'}}));
    assert.match(fallback,/character-initial/);
    assert.doesNotMatch(fallback,/<svg|<img/);
    const portraits = CHARACTERS.map(({id}) =>
      renderToStaticMarkup(React.createElement(CharacterPortrait, {profile: {character_id: id}}))
        .match(/src="[^"]+personajes\/([^"]+\.png)"/)?.[1]
    ).filter(Boolean);
    assert.equal(portraits.length, 20);
    assert.equal(new Set(portraits).size, 20);
    const {CharacterPicker}=await vite.ssrLoadModule('/src/features/characters/CharacterPicker.jsx');
    const inventory = {enabled: CHARACTERS.map(({id}) => id), reservations: [
      {character_id: 'basilio', display_name: 'Beto', mine: false},
      {character_id: 'ulises', display_name: 'Ulises', mine: true},
    ]};
    const picker = id => renderToStaticMarkup(React.createElement(CharacterPicker, {inventory, characterId: id}));
    assert.equal((picker('alba').match(/type="radio"/g) ?? []).length, 20);
    assert.match(picker('alba'), /<input(?=[^>]*disabled="")(?=[^>]*value="basilio")[^>]*>/);
    assert.match(picker('ulises'), /<input(?=[^>]*checked="")(?=[^>]*value="ulises")[^>]*>/);

    assert.doesNotMatch(svg,/character-body|character-arm|character-head/);
    for(const n of [1,3,8,17,25]){
      const players=CHARACTERS.slice(0,n).map((person,i)=>({
        id:`player-${i}`,display_name:`Jugador ${i+1}`,character_id:person.id,
      }));
      const rendered=renderToStaticMarkup(React.createElement(GameAudience,{players,scene:'writing'}));
      assert.equal((rendered.match(/class="game-audience-player"/g)??[]).length,n);
      assert.doesNotMatch(rendered,/presenter|arena-tiers|micrófono/i);
    }
  }finally{await vite.close();}
});
