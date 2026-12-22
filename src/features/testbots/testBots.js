import { roomRpc } from '../../lib/supabase/lobby.js';
import { quizRpc } from '../adivinalo/quizSession.js';
import { AVATARS } from '../lobby/avatars.js';
import { readPlayerGame } from '../lobby/gameSession.js';

// Modo test: jugadores de prueba que viven en la tele. Cada uno es un jugador de verdad (su propia sesión anónima,
// entra con QR como cualquiera) y juega solo con respuestas preparadas, usando las mismas funciones que un móvil.
// No toca reglas ni puntos: el servidor los trata igual que a cualquier jugador.

export const BOT_PREFIX = 'Bot ';
export const isBot = player => String(player?.display_name ?? '').startsWith(BOT_PREFIX);
const NAMES = ['Paco', 'Lola', 'Pepe'];
const POLL_MS = 1200;
const pick = list => list[Math.floor(Math.random() * list.length)];
const delay = () => 1200 + Math.random() * 1800;

const ANSWERS = ['Un pato con gafas de sol', 'La suegra en patinete', 'Bailar sevillanas en el ascensor',
  'Un calcetín desparejado', 'Croquetas de la abuela', 'Llorar con los anuncios de turrón', 'El wifi del vecino',
  'Un unicornio en paro', 'Cantar en la ducha a gritos', 'Dormirse en misa'];
const LINES = [['Primero se ríe', 'después llora', 'y al final se come el turrón'],
  ['Llega tarde', 'trae hielo', 'y se va el primero'], ['Abre la nevera', 'mira dentro', 'y la vuelve a cerrar']];
const LIES = ['un pingüino', 'Mallorca', 'el queso', 'cien años', 'los martes', 'una cuchara', 'el abuelo', 'Japón',
  'el chocolate', 'una lechuza', 'mil quinientos', 'el bigote'];

// Un garabato al azar (3 trazos) en el lienzo normalizado 0–1000.
function doodle() {
  const inks = ['negro', 'rojo', 'azul', 'verde', 'morado', 'naranja'];
  return Array.from({ length: 3 }, () => {
    let x = 200 + Math.random() * 600, y = 200 + Math.random() * 600;
    const points = Array.from({ length: 18 }, () => {
      x = Math.max(20, Math.min(980, x + (Math.random() - .5) * 120));
      y = Math.max(20, Math.min(980, y + (Math.random() - .5) * 120));
      return [Math.round(x), Math.round(y)];
    });
    return { ink: pick(inks), width: 'medio', erase: false, points };
  });
}

function memoryStorage() {
  const data = new Map();
  return { getItem: key => data.get(key) ?? null, setItem: (key, value) => data.set(key, value), removeItem: key => data.delete(key) };
}

async function newClient(index) {
  const url = import.meta.env.VITE_SUPABASE_URL?.trim();
  const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY?.trim() || import.meta.env.VITE_SUPABASE_ANON_KEY?.trim();
  const { createClient } = await import('@supabase/supabase-js');
  return createClient(url, key, { auth: { storage: memoryStorage(), storageKey: 'adriagame-bot-' + index,
    persistSession: true, autoRefreshToken: true, detectSessionInUrl: false } });
}

class Bot {
  constructor(index, room, taken) {
    this.index = index;
    this.room = room;
    this.taken = taken;
    this.name = BOT_PREFIX + NAMES[index % NAMES.length];
    this.done = new Set();
    this.pending = new Set();
    this.alive = true;
    this.lastBeat = 0;
  }

  async start() {
    this.client = await newClient(this.index);
    const signed = await this.client.auth.signInAnonymously();
    if (signed.error) throw signed.error;
    let joined;
    // Las salas con personajes los piden; si no, se entra con un avatar como en el móvil.
    const inventory = await roomRpc(this.client, 'get_room_characters', { p_code: this.room.code }).catch(() => null);
    if (inventory?.enabled?.length) {
      const busy = new Set([...(inventory.reservations ?? []).map(item => item.character_id), ...this.taken]);
      const free = (inventory.enabled ?? []).filter(id => !busy.has(id));
      const character = free[(this.index * 7) % Math.max(1, free.length)];
      this.taken.add(character);
      joined = await roomRpc(this.client, 'choose_room_character',
        { p_code: this.room.code, p_name: this.name, p_character_id: character, p_accessory_id: 'none' });
    } else {
      joined = await roomRpc(this.client, 'join_room', { p_code: this.room.code, p_name: this.name, p_avatar_id: AVATARS[this.index % AVATARS.length].id });
    }
    this.player = joined.player;
    void this.loop();
    return this.player;
  }

  stop() { this.alive = false; }

  // Hace una acción una sola vez (por clave) tras una pausa corta, como haría una persona.
  later(key, run) {
    if (this.done.has(key) || this.pending.has(key)) return;
    this.pending.add(key);
    setTimeout(async () => {
      if (!this.alive) return;
      try { await run(); this.done.add(key); } catch { /* se reintenta en el siguiente turno */ }
      this.pending.delete(key);
    }, delay());
  }

  async loop() {
    while (this.alive) {
      try { await this.turn(); } catch { /* un fallo suelto no para al bot */ }
      await new Promise(resolve => setTimeout(resolve, POLL_MS));
    }
  }

  async turn() {
    const { client, room } = this;
    if (Date.now() - this.lastBeat > 5000) {
      this.lastBeat = Date.now();
      await roomRpc(client, 'heartbeat_player', { p_room_id: room.id }).catch(() => {});
    }
    const mode = await quizRpc(client, 'room_mode', { p_room_id: room.id });
    if (!mode || !['playing', 'finished'].includes(mode.status)) return;
    const fiesta = await quizRpc(client, 'fiesta_state', { p_room_id: room.id }).catch(() => null);
    if (fiesta && fiesta.phase !== 'playing') return this.fiesta(fiesta);
    if (mode.mode === 'mentiroso') return this.lie(await quizRpc(client, 'lie_state', { p_room_id: room.id }));
    if (mode.mode === 'dibujalo') return this.sketch(await quizRpc(client, 'sketch_state', { p_room_id: room.id }));
    if (mode.mode === 'adivinalo') return this.quiz(await quizRpc(client, 'quiz_state', { p_room_id: room.id }));
    if (mode.mode === 'respondelo') return this.respondelo(await readPlayerGame(client, room.code).catch(() => null));
  }

  fiesta(view) {
    const send = (kind, value) => quizRpc(this.client, 'fiesta_send', { p_match: view.id, p_version: view.version, p_kind: kind, p_value: value });
    if (view.phase === 'ball' && view.ball?.dropper === view.me) this.later('drop/' + view.id + '/' + view.version, () => send('drop'));
    if (view.phase === 'final_vote' && view.final && !view.final.voted) {
      const options = view.final.candidates.filter(candidate => !candidate.mine);
      if (options.length) this.later('final/' + view.id + '/' + view.final.index, () => send('vote', pick(options).id));
    }
  }

  lie(view) {
    if (!view?.me) return;
    const send = (kind, value) => quizRpc(this.client, 'lie_send', { p_match: view.id, p_version: view.version, p_kind: kind, p_value: value });
    if (view.phase === 'write' && !view.my_lie) {
      this.later('lie/' + view.id + '/' + view.number + '/' + view.round, async () => {
        const options = LIES.filter(text => text.toLowerCase() !== String(view.answer ?? '').toLowerCase());
        await send('lie', pick(options));
      });
    }
    if (view.phase === 'vote' && !view.excluded && !view.voted) {
      const options = (view.options ?? []).filter(option => !option.mine);
      if (options.length) this.later('vote/' + view.id + '/' + view.number, () => send('vote', pick(options).id));
    }
  }

  sketch(view) {
    if (!view?.me) return;
    const send = (kind, value, revision) => quizRpc(this.client, 'sketch_send',
      { p_match: view.id, p_version: view.version, p_kind: kind, p_value: value, p_revision: revision });
    if (view.phase === 'draw') {
      for (const task of view.tasks ?? []) {
        if (!task.confirmed) this.later('draw/' + view.id + '/' + task.number, () => send('confirm', { number: task.number, strokes: doodle() }, 1));
      }
    }
    if (view.phase === 'vote' && !view.excluded && !view.voted) {
      this.later('vote/' + view.id + '/' + view.round + '/' + view.number, () => send('vote', pick(['A', 'B'])));
    }
  }

  quiz(view) {
    if (view?.phase !== 'answering') return;
    const me = view.players?.find(player => player.id === view.me);
    if (!me || me.answered) return;
    const type = view.question?.type;
    const response = type === 'truefalse' ? Math.random() < .5
      : type === 'number' ? Math.round(Math.random() * 100)
      : type === 'order' ? [0, 1, 2, 3].sort(() => Math.random() - .5)
      : Math.floor(Math.random() * 4);
    this.later('quiz/' + view.id + '/' + view.position,
      () => quizRpc(this.client, 'quiz_submit_answer', { p_match_id: view.id, p_position: view.position, p_response: response }));
  }

  respondelo(view) {
    const match = view?.match;
    if (!match) return;
    const question = match.my_question;
    if (question && !question.submitted && match.phase === 'answering') {
      const value = (question.lines_required ?? 1) === 3 ? JSON.stringify(pick(LINES)) : pick(ANSWERS);
      this.later('answer/' + question.duel_id, () => roomRpc(this.client, 'match_submit', { p_duel_id: question.duel_id, p_kind: 'answer', p_value: value }));
    }
    if (match.phase === 'voting') {
      for (const duel of match.duels ?? []) {
        if (duel.can_vote && !duel.my_vote && duel.options?.length) {
          this.later('vote/' + duel.duel_id, () => roomRpc(this.client, 'match_submit', { p_duel_id: duel.duel_id, p_kind: 'vote', p_value: pick(duel.options).option }));
        }
      }
    }
  }
}

// Los bots de esta tele (se pierden al recargar la página; los que queden en la sala se pueden quitar).
const bots = [];

export async function addTestBots(room, count = 3) {
  const taken = new Set();
  const added = [];
  for (let index = 0; index < count; index += 1) {
    const bot = new Bot(bots.length + index, room, taken);
    added.push(await bot.start());
    bots.push(bot);
  }
  return added;
}

// Quita de la sala a todos los jugadores de prueba (también los de una sesión anterior de la tele).
export async function removeTestBots(hostClient, room, players) {
  bots.splice(0).forEach(bot => bot.stop());
  for (const player of players.filter(isBot)) {
    await roomRpc(hostClient, 'remove_player', { p_room_id: room.id, p_player_id: player.id }).catch(() => {});
  }
}

export const runningBots = () => bots.length;
