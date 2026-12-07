import { getSupabaseClient } from './client.js';

const messages = {
  NETWORK: 'No se pudo conectar. Comprueba tu conexión e inténtalo de nuevo.',
  AUTH: 'Supabase no pudo iniciar o recuperar tu sesión.',
  ANONYMOUS_DISABLED: 'El acceso anónimo está desactivado en el proyecto de Supabase.',
  CONFIG: 'Falta configurar la conexión con Supabase.',
  RPC: 'El servidor no pudo completar la operación. Inténtalo de nuevo.',
  INTERNAL_ERROR: 'El servidor no pudo completar la operación. Inténtalo de nuevo.',
  ROOM_NOT_FOUND: 'No encontramos la sala. Escanea el QR actual de la televisión.',
  ROOM_CLOSED: 'Esta sala está cerrada.',
  ROOM_FULL: 'La sala está llena.',
  PLAYER_REMOVED: 'El anfitrión te ha expulsado de esta sala.',
  PLAYER_EXPIRED: 'Tu plaza ha caducado. Puedes intentar entrar de nuevo.',
  NOT_AUTHORIZED: 'Tu sesión no tiene permiso para esta sala.',
  INVALID_NAME: 'Introduce un nombre de entre 1 y 24 caracteres.',
  INVALID_AVATAR: 'Elige un avatar disponible.',
  SESSION_EXPIRED: 'Tu sesión ha caducado. La TV solo recuperará su sala si mantiene la misma identidad.',
  RATE_LIMITED: 'Demasiados intentos. Espera un poco y vuelve a intentarlo.',
};

export class LobbyError extends Error {
  constructor(kind, code) {
    super(messages[code] ?? messages.RPC);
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
    const { data, error } = await client.auth.getSession();
    if (error) throw authError(error);
    if (!data.session) {
      const result = await client.auth.signInAnonymously();
      if (result.error) throw authError(result.error);
      if (!result.data.session) throw new LobbyError('auth', 'AUTH');
    }
    return client;
  }

  return navigator.locks
    ? navigator.locks.request('adria-lobby-auth', restoreOrSignIn)
    : restoreOrSignIn();
}

function authError(error) {
  if (error.code === 'anonymous_provider_disabled') return new LobbyError('auth', 'ANONYMOUS_DISABLED');
  if (error.status === 429) return new LobbyError('auth', 'RATE_LIMITED');
  if (error.name === 'AuthRetryableFetchError') return new LobbyError('network', 'NETWORK');
  return new LobbyError('auth', 'AUTH');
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
