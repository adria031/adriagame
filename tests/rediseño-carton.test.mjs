import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { createServer } from 'vite';
import { CHARACTERS } from '../src/features/characters/catalog.js';
import { NARRATOR_LINES, narratorLine, narratorCueKey } from '../src/features/lobby/narratorLines.js';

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
test('los veinte retratos tienen identificadores distintos y las reservas históricas son compatibles', async () => {
  const vite = await createServer({ server: { middlewareMode: true }, logLevel: 'error' });
  try {
    const { CharacterPortrait } = await vite.ssrLoadModule('/src/ui/components/CharacterPortrait.jsx');
    const { CharacterPicker } = await vite.ssrLoadModule('/src/ui/mobile/Screens.jsx');
    const { CHARACTERS_UI, LEGACY_CHARACTER_MAP } = await vite.ssrLoadModule('/src/ui/adapters/characters.js');
    assert.equal(new Set(CHARACTERS_UI.map(row => row.id)).size, 20);
    const markup = renderToStaticMarkup(React.createElement(CharacterPortrait, { characterId: 'ulises' }));
    assert(markup.includes('/media/characters/' + LEGACY_CHARACTER_MAP.ulises + '.png'));
    const inventory = { enabled: CHARACTERS.map(row => row.id), reservations: [
      { character_id: 'basilio', display_name: 'Beto', mine: false },
      { character_id: 'ulises', display_name: 'Ulises', mine: true },
    ] };
    const picker = renderToStaticMarkup(React.createElement(CharacterPicker, { inventory, characterId: 'ulises' }));
    assert.equal((picker.match(/type="radio"/g) ?? []).length, 20);
    assert.match(picker, /<input(?=[^>]*disabled="")(?=[^>]*value="basilio")[^>]*>/);
    assert.match(picker, /Conservas tu reserva/);
    assert.doesNotMatch(picker, /value="ulises"/);
  } finally { await vite.close(); }
});
