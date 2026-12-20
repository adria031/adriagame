import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { createServer } from 'vite';
import { CHARACTERS_UI } from '../src/ui/adapters/characters.js';

test('la sala presenta cinco modos alrededor del QR y activa Respóndelo con concursantes', async () => {
  const vite = await createServer({ server: { middlewareMode: true }, logLevel: 'error' });
  try {
    const { LobbyScene } = await vite.ssrLoadModule('/src/ui/tv/Scenes.jsx');
    for (const size of [0, 1, 3, 8, 17, 20]) {
      const players = CHARACTERS_UI.slice(0, size).map((character, i) => ({
        id: String(i), display_name: `Jugador ${i + 1}`, character_id: character.serverId,
      }));
      const markup = renderToStaticMarkup(React.createElement(LobbyScene, {
        players, connected: size, arrivals: [], launchers: { respondelo() {}, adivinalo() {}, mentiroso() {}, dibujalo() {}, fiesta() {} }, url: 'https://example.com/play/ADRIA',
      }));
      assert.match(markup, /Escanea el QR/);
      assert.match(markup, /href="https:\/\/example.com\/play\/ADRIA"/);
      assert.equal((markup.match(/<img /g) ?? []).length, size);
      assert.equal((markup.match(/<button /g) ?? []).length, 5);
      // Sin máximo: Mentiroso, Dibújalo y La Gran Fiesta desde 3; Adivínalo desde 2; Respóndelo desde 1.
      assert.equal((markup.match(/disabled=""/g) ?? []).length, size >= 3 ? 0 : size === 2 ? 3 : size === 1 ? 4 : 5);
      assert(markup.indexOf('Respóndelo') < markup.indexOf('Escanea el QR'));
      assert(markup.indexOf('Escanea el QR') < markup.indexOf('Adivínalo'));
      assert.match(markup, size >= 3 ? /Fiesta.*Jugar/ : /Fiesta.*Mínimo 3 jugadores/);
      assert.doesNotMatch(markup, /<nav|Bruno|Vera/);
    }
  } finally { await vite.close(); }
});
