import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { createServer } from 'vite';
import { CHARACTERS } from '../src/features/characters/catalog.js';

/**
 * SSR smoke test: unlike a bundler, actually executes the TV component tree.
 * No browser, Supabase or Vercel deployment required.
 */
test('StageArena renders one, three and twenty-five contestants',async()=>{
  const vite = await createServer({
    server:{middlewareMode:true},
    appType:'custom',
    logLevel:'error',
  });
  try {
    const { StageArena }=await vite.ssrLoadModule('/src/features/lobby/StageArena.jsx');
    for (const size of [1,3,25]) {
      const players=CHARACTERS.slice(0,size).map((person,i)=>({
        id:`player-${i}`,player_id:`player-${i}`,seat_number:i+1,
        display_name:`Jugador ${i+1}`,character_id:person.id,
        accessory_id:'none',status:'connected',
      }));
      const markup=renderToStaticMarkup(React.createElement(StageArena,{
        players,scene:'tiebreak',motion:false,
        activity:Object.fromEntries(players.map(p=>[p.id,'pending'])),
        tiedPlayerIds:players.slice(0,2).map(p=>p.id),
      }));
      assert.match(markup,/Gradas del plató/);
      assert.equal((markup.match(/class="arena-player"/g)??[]).length,size);
      assert.match(markup,/data-scene="tiebreak"/);
      assert.match(markup,/show-visual-effects/);
    }
  } finally {
    await vite.close();
  }
});
