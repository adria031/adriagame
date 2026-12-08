import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { createServer } from 'vite';
import { CHARACTERS_UI } from '../src/ui/adapters/characters.js';

test('escritura muestra participantes y progreso sin una clasificación', async () => {
  const vite = await createServer({ server: { middlewareMode: true }, logLevel: 'error' });
  try {
    const { WritingScene } = await vite.ssrLoadModule('/src/ui/tv/Scenes.jsx');
    for (const size of [1, 3, 20]) {
      const participants = CHARACTERS_UI.slice(0, size).map((person, i) => ({
        player_id: String(i), display_name: `Jugador ${i + 1}`, character_id: person.serverId,
      }));
      const markup = renderToStaticMarkup(React.createElement(WritingScene, {
        participants, activity: { 0: 'complete' }, progress: { submitted: 1, expected: size },
      }));
      assert.match(markup, /¡A escribir en el móvil!/);
      assert.equal((markup.match(/<img /g) ?? []).length, size);
      assert.match(markup, /Respuesta enviada/);
      assert.doesNotMatch(markup, /Clasificación/);
    }
  } finally { await vite.close(); }
});
