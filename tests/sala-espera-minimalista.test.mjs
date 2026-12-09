import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { createServer } from 'vite';
import { CHARACTERS_UI } from '../src/ui/adapters/characters.js';

test('la sala presenta cuatro modos alrededor del QR y activa Respóndelo con concursantes', async () => {
  const vite = await createServer({ server: { middlewareMode: true }, logLevel: 'error' });
  try {
    const { LobbyScene } = await vite.ssrLoadModule('/src/ui/tv/Scenes.jsx');
    for (const size of [0, 1, 3, 8, 17, 20]) {
      const players = CHARACTERS_UI.slice(0, size).map((character, i) => ({
        id: String(i), display_name: `Jugador ${i + 1}`, character_id: character.serverId,
      }));
      const markup = renderToStaticMarkup(React.createElement(LobbyScene, {
        players, connected: size, arrivals: [], launchers: { respondelo() {}, adivinalo() {}, dibujalo() {}, fiesta() {} }, url: 'https://example.com/play/ADRIA',
      }));
      assert.match(markup, /Escanea el QR/);
      assert.match(markup, /href="https:\/\/example.com\/play\/ADRIA"/);
      assert.equal((markup.match(/<img /g) ?? []).length, size);
      assert.equal((markup.match(/<button /g) ?? []).length, 4);
      // Dibújalo y La Gran Fiesta: de 4 a 8 jugadores; Adivínalo desde 2; Respóndelo desde 1.
      assert.equal((markup.match(/disabled=""/g) ?? []).length, size >= 4 && size <= 8 ? 0 : size > 8 ? 2 : size >= 2 ? 2 : size === 1 ? 3 : 4);
      assert(markup.indexOf('Respóndelo') < markup.indexOf('Escanea el QR'));
      assert(markup.indexOf('Escanea el QR') < markup.indexOf('Adivínalo'));
      assert.match(markup, size >= 4 && size <= 8 ? /Fiesta.*Jugar/ : size > 8 ? /Fiesta.*Máximo 8 jugadores/ : /Fiesta.*Mínimo 4 jugadores/);
      assert.doesNotMatch(markup, /<nav|Bruno|Vera/);
    }
  } finally { await vite.close(); }
});
