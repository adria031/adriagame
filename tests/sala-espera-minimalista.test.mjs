import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { createServer } from 'vite';
import { CHARACTERS } from '../src/features/characters/catalog.js';

test('la sala de espera es solo QR central, texto y caras, sin plató ni presentadores', async () => {
  const vite = await createServer({ server: { middlewareMode:true }, appType:'custom', logLevel:'error' });
  try {
    const { Stage } = await vite.ssrLoadModule('/src/features/lobby/Stage.jsx');
    for (const size of [0,1,3,8,17,25]) {
      const players=CHARACTERS.slice(0,size).map((character,i)=>({
        id:`player-${i}`,seat_number:i+1,display_name:`Jugador ${i+1}`,
        character_id:character.id,accessory_id:'none',status:'connected',
      }));
      const rendered=renderToStaticMarkup(React.createElement(Stage,{
        players,connected:size,arrivals:[],url:'https://example.com/j/1234',code:'ABCD',
        disabled:false,onStart:()=>{},fullMatch:false,motion:false,
      }));
      assert.match(rendered,/>Escanea el QR</);
      assert.match(rendered,/minimal-lobby-qr/);
      assert.equal((rendered.match(/class="minimal-lobby-player"/g)??[]).length,size);
      assert.doesNotMatch(rendered,/Bruno|Vera|Sala de espera|QUE EMPIECE|arcade-lobby-head|presenter-marks/);
      assert.doesNotMatch(rendered,/class="arena/);
      assert.equal(rendered.includes('>Iniciar partida</button>'),size>0);
      assert.match(rendered,/href="https:\/\/example.com\/j\/1234"/);
    }
  } finally { await vite.close(); }
});
