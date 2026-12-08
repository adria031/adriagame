import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { createServer } from 'vite';
import { CHARACTERS_UI } from '../src/ui/adapters/characters.js';

test('la sala solo presenta QR, retratos y el inicio cuando hay concursantes', async () => {
  const vite = await createServer({ server: { middlewareMode: true }, logLevel: 'error' });
  try {
    const { LobbyScene } = await vite.ssrLoadModule('/src/ui/tv/Scenes.jsx');
    for (const size of [0, 1, 3, 8, 17, 20]) {
      const players = CHARACTERS_UI.slice(0, size).map((character, i) => ({
        id: String(i), display_name: `Jugador ${i + 1}`, character_id: character.serverId,
      }));
      const markup = renderToStaticMarkup(React.createElement(LobbyScene, {
        players, connected: size, arrivals: [], url: 'https://example.com/play/ADRIA',
      }));
      assert.match(markup, /Escanea el QR/);
      assert.match(markup, /href="https:\/\/example.com\/play\/ADRIA"/);
      assert.equal((markup.match(/<img /g) ?? []).length, size);
      assert.equal(markup.includes('>Jugar</button>'), size > 0);
      assert.doesNotMatch(markup, /<nav|Bruno|Vera/);
    }
  } finally { await vite.close(); }
});
