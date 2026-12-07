import { getSupabaseClient } from './client.js';

const messages = {
  NETWORK: 'No se pudo conectar. Comprueba tu conexión e inténtalo de nuevo.',
  AUTH: 'Supabase no pudo iniciar o recuperar tu sesión.',
  AUTH_KEY_REJECTED: 'Supabase rechazó la clave del navegador. Revisa la clave pública configurada en Vercel.',
  ANONYMOUS_DISABLED: 'El acceso anónimo está desactivado en el proyecto de Supabase.',
  CONFIG: 'Falta configurar la conexión con Supabase.',
  RPC: 'El servidor no pudo completar la operación. Inténtalo de nuevo.',
  INTERNAL_ERROR: 'El servidor no pudo completar la operación. Inténtalo de nuevo.',
  ROOM_NOT_FOUND: 'No encontramos la sala. Escanea el QR actual de la televisión.',
  ROOM_CLOSED: 'Esta sala está cerrada.',
  NOT_ENOUGH_PLAYERS: 'Conecta al menos a un jugador para empezar.',
  PLAYER_REMOVED: 'El anfitrión te ha expulsado de esta sala.',
  PLAYER_EXPIRED: 'Tu plaza ha caducado. Puedes intentar entrar de nuevo.',
  NOT_AUTHORIZED: 'Tu sesión no tiene permiso para esta sala.',
  INVALID_NAME: 'Introduce un nombre de entre 1 y 24 caracteres.',
  INVALID_VOTE: 'Elige una de las dos respuestas.',
  NOT_ELIGIBLE_TO_VOTE: 'No puedes votar en tu propio duelo.',
  VOTE_ALREADY_CAST: 'Tu voto ya está confirmado y no se puede cambiar.',
  VOTE_DEADLINE_PASSED: 'Se acabó el tiempo para votar.',
  INVALID_ANSWER: 'Escribe entre 1 y 200 caracteres.',
  ANSWER_DEADLINE_PASSED: 'Se acabó el tiempo.',
  ANSWER_ALREADY_SUBMITTED: 'Tu respuesta ya está confirmada.',
  MATCH_PAUSED: 'La partida está en pausa.',
  STALE_PHASE: 'La fase ha cambiado. Actualizando la partida.',
  DEADLINE_REACHED: 'El plazo ha terminado.',
  DEADLINE_NOT_REACHED: 'La fase sigue abierta. Espera a que termine el plazo.',
  NO_QUESTIONS_AVAILABLE: 'El catálogo publicado no tiene suficientes preguntas para iniciar con este grupo.',
  INVALID_PHASE: 'Esta acción no está disponible en la fase actual.',
  CHARACTER_TAKEN: 'Alguien acaba de elegir ese personaje. Selecciona otro.',
  INVALID_CHARACTER: 'Elige un personaje disponible.',
  INVALID_ACCESSORY: 'Elige un accesorio disponible.',
  INVALID_AVATAR: 'Elige un avatar disponible.',
  SESSION_EXPIRED: 'Tu sesión ha caducado. La TV solo recuperará su sala si mantiene la misma identidad.',
  RATE_LIMITED: 'Demasiados intentos. Espera un poco y vuelve a intentarlo.',
};

export class LobbyError extends Error {
  constructor(kind, code, diagnostics) {
    const details = diagnostics && [
      diagnostics.operation,
      diagnostics.status && 'HTTP ' + diagnostics.status,
      diagnostics.errorCode && 'código ' + diagnostics.errorCode,
    ].filter(Boolean).join(' · ');
    const message = messages[code] ?? messages.RPC;
    super(details ? message + ' (' + details + ')' : message);
    this.kind = kind;
    this.code = code;
  }
}

export function endsRoom(error) {
  return ['ROOM_CLOSED', 'ROOM_NOT_FOUND', 'NOT_AUTHORIZED', 'PLAYER_REMOVED', 'PLAYER_EXPIRED', 'SESSION_EXPIRED'].includes(error?.code);
}

let authentication;

export function lobbyClient() {
  authentication ??= authenticate().finally(() => { authentication = undefined; });
  return authentication;
}

async function authenticate() {
  let client;
  try {
    client = await getSupabaseClient();
  } catch {
    throw new LobbyError('config', 'CONFIG');
  }
  if (!client) throw new LobbyError('config', 'CONFIG');

  async function restoreOrSignIn() {
    let restored = await authStep('getSession', () => client.auth.getSession());
    if (['refresh_token_not_found', 'refresh_token_already_used', 'session_not_found'].includes(restored.error?.code)) {
      // The SDK discards a definitively invalid stored session. Re-read it
      // before creating a new identity, in case another tab restored it.
      restored = await authStep('getSession', () => client.auth.getSession());
    }
    if (restored.error) throw authError('getSession', restored.error);
    if (!restored.data?.session) {
      const result = await authStep('signInAnonymously', () => client.auth.signInAnonymously());
      if (result.error) throw authError('signInAnonymously', result.error);
      if (!result.data?.session) {
        throw new LobbyError('auth', 'AUTH', { operation: 'signInAnonymously', errorCode: 'SESSION_MISSING' });
      }
    }
    return client;
  }

  return navigator.locks
    ? navigator.locks.request('adria-lobby-auth', restoreOrSignIn)
    : restoreOrSignIn();
}

async function authStep(operation, run) {
  try {
    return await run();
  } catch (error) {
    throw authError(operation, error);
  }
}

function authError(operation, error) {
  const status = Number.isInteger(error?.status) && error.status >= 100 && error.status <= 599
    ? error.status : undefined;
  const code = error?.code;
  const errorCode = typeof code === 'string' && /^[a-z][a-z0-9_]{0,47}$/.test(code)
    ? code : undefined;
  const diagnostics = { operation, status, errorCode };

  if (code === 'anonymous_provider_disabled') return new LobbyError('auth', 'ANONYMOUS_DISABLED', diagnostics);
  if (status === 429) return new LobbyError('auth', 'RATE_LIMITED', diagnostics);
  if (status === 401 && operation === 'signInAnonymously') return new LobbyError('auth', 'AUTH_KEY_REJECTED', diagnostics);
  if (error?.name === 'AuthRetryableFetchError') return new LobbyError('network', 'NETWORK', diagnostics);
  return new LobbyError('auth', 'AUTH', diagnostics);
}

export async function roomRpc(client, operation, parameters) {
  let result;
  try {
    result = await client.rpc(operation, parameters).abortSignal(AbortSignal.timeout(10000));
  } catch {
    throw new LobbyError('network', 'NETWORK');
  }

  if (result.status === 0) throw new LobbyError('network', 'NETWORK');
  if (result.status === 401) throw new LobbyError('auth', 'SESSION_EXPIRED');
  if (result.status === 429) throw new LobbyError('rpc', 'RATE_LIMITED');
  if (result.error) throw new LobbyError('rpc', 'RPC');
  if (result.data?.ok === true && result.data.data) return result.data.data;
  const code = result.data?.error?.code ?? 'RPC';
  throw new LobbyError(code === 'SESSION_EXPIRED' ? 'auth' : 'rpc', code);
}
