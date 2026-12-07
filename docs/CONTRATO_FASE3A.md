# Adria Game — Contrato de implementación 3A (inicio y recuperación)

> Los límites históricos de participantes de este documento quedan sustituidos por la [decisión de aforo libre](CAMBIO_AFORO_LIBRE.md).

Fecha: 7 diciembre 2026. **Propuesta técnica para revisión de Codex; sin migración aplicada.** Reglas de producto: `docs/REGLAS_MOTOR_FASE3.md`. No introduce preguntas, respuestas ni votaciones. Conserva la migración existente y todas las pantallas del lobby.

## Resultado funcional de esta etapa

- Con 8–16 jugadores **conectados** en el momento de inicio, la TV pulsa «Comenzar» y pasa a una vista provisional de partida (estado `starting`). Supabase congela lista e identidades. Nadie nuevo entra una vez iniciada.
- TV y móviles observan una única partida persistente, incluso al recargar o reconectar. Doble clic o dos pestañas del anfitrión nunca generan dos partidas.
- El QR y la ruta móvil `/play/:code` permanecen. Si un miembro recarga cuando `rooms.status='playing'`, recupera su partida mediante una lectura autorizada por su identidad previa. Un visitante ajeno no obtiene información sobre la partida.
- Se permite arrancar la partida con 8–16 conectados, pero la lista inmovilizada queda determinada en la misma transacción; no confiar en el contador dibujado por React. Los jugadores sin latido válido (>90 s) no forman parte del reparto.

## Esquema propuesto

### `public.games`

- `id uuid PRIMARY KEY DEFAULT gen_random_uuid()`
- `room_id uuid NOT NULL REFERENCES public.rooms(id) ON DELETE CASCADE`
- `status text NOT NULL DEFAULT 'starting'` (por ahora únicamente `starting`; fases posteriores ampliarán el check)
- `round_number smallint NOT NULL DEFAULT 1` (1..3)
- `phase_version integer NOT NULL DEFAULT 1`
- `phase_started_at timestamptz NOT NULL`, definido por servidor al iniciar
- `phase_deadline timestamptz NULL` (sin temporizador aún)
- `started_at timestamptz NOT NULL DEFAULT now()`, `finished_at timestamptz NULL`
- **Restricción de una partida actual por sala**: en 3A `UNIQUE(room_id)`; evaluar permitir partidas históricas solo si el producto lo necesita después. No crear un historial de partidas ficticio en esta fase.

### `public.game_players`

- `game_id uuid NOT NULL REFERENCES public.games(id) ON DELETE CASCADE`
- `player_id uuid NOT NULL REFERENCES public.players(id)`
- `user_id uuid NOT NULL REFERENCES auth.users(id)` para autorización estable y recuperación sin leer fichas ajenas
- `seat_number smallint NOT NULL CHECK(seat_number BETWEEN 1 AND 16)`
- `display_name text NOT NULL`, `avatar_id text NOT NULL` (captura al inicio)
- `PRIMARY KEY(game_id,player_id)`; `UNIQUE(game_id,user_id)`; `UNIQUE(game_id,seat_number)`
- La autorización comprueba el UID mediante JWT (`auth.uid()`), nunca por un parámetro de UID del cliente.

### Seguridad

- RLS habilitado en ambas tablas; **sin permisos de acceso directo** para `anon` ni `authenticated` (lecturas únicamente mediante RPC revisadas). Escrituras exclusivamente mediante lógica privilegiada auditada, `search_path=''`, nombres SQL cualificados y permisos `EXECUTE` explícitos solo para `authenticated`.
- Evitar filtrar el token, UID del anfitrión, UID de los jugadores o datos de otras salas.
- Conservar el canal privado de la sala y emitir aviso mínimo `room_changed` al comenzar, además de consultas periódicas.

## RPC acordadas para 3A

### `start_game(p_room_id uuid) RETURNS jsonb`

- Solo propietario autenticado de `rooms.host_user_id`, con sala vigente en `lobby`.
- Bloqueo de fila `rooms FOR UPDATE` para serializar inicio con altas, expulsiones y latidos existentes; tiempo `clock_timestamp()` obtenido **después** del bloqueo.
- Comprobar 8–16 personas de `players.status='active'` y `last_seen_at >= t - interval '90 seconds'`, excluyendo host si aparece en jugadores por error de uso.
- Crear `games` + filas `game_players` + actualizar `rooms.status='playing'` dentro de la **misma transacción**.
- Idempotencia: si existe partida de la sala y pertenece al mismo host, devolver **la misma partida**, incluso si el anfitrión reintenta tras una pérdida de conexión. Ante sala cerrada no crear nada.
- Lista congelada de participantes con orden estable (por ejemplo `joined_at,id`) y sin modificación posterior en esta fase.
- Respuesta `{ok:true,data:{game:{id,status,round_number,phase_version,phase_started_at,phase_deadline},room:{id,code,status},player_count}}`.
- Errores estables `SESSION_EXPIRED`, `NOT_AUTHORIZED`, `ROOM_CLOSED`, `NOT_ENOUGH_PLAYERS`, `INTERNAL_ERROR`. El cliente no establece estado ni número de ronda.

### `get_game_view(p_code text) RETURNS jsonb`

- Función de **recuperación segura por código QR**, no función de búsqueda pública. Solo permite respuestas a `auth.uid()` que sea **host de la sala** o que esté incluido en `game_players` para esa partida y no expulsado.
- Durante `playing`: devuelve `{game:{id,status,round_number,phase_version,phase_started_at,phase_deadline},room:{id,code,status},role:'host'|'player',me:{player_id,display_name,avatar_id}|null,participants:[{player_id,display_name,avatar_id,seat_number}]}`. Sin UID ni claves. Si no está autorizado: `NOT_AUTHORIZED`, sin detalles de participantes.
- Si la partida aún no existe y el móvil no es host ni jugador, responder `NOT_AUTHORIZED`; para **nuevas altas** en lobby se continúa usando `get_joinable_room`.
- Cuando se recarga la TV, puede consultar por el código que acaba de recuperar desde `ensure_host_room()`.
- Errores `SESSION_EXPIRED`, `ROOM_NOT_FOUND`, `NOT_AUTHORIZED`, `ROOM_CLOSED`, `INTERNAL_ERROR`.
- Codex debe confirmar que no aparece una diferencia explotable entre código inexistente y partida protegida; nunca devolver datos por conocer solamente el código QR.

## Puntos críticos de integración

1. **Móvil en jugando**: el `PlayerEntry.jsx` actual invoca `get_joinable_room` antes de recuperar su ficha, y `readPlayer()` repite esa consulta periódicamente. Esa RPC **rechaza salas playing**. En 3A añadir ruta de recuperación que consulte `get_game_view(p_code)` cuando `get_joinable_room` indique cierre a nuevos jugadores; nunca eliminar el control de autorización o habilitar nuevas altas en playing.
2. **Heartbeat de jugadores**: `heartbeat_player` existente solo renueva plazas con `last_seen_at < 10 min`; para participantes congelados de una partida deberá permitir recuperar tras desconexión prolongada (p.ej. más de diez minutos) sin reasignar una plaza de lobby. En esta fase proponer **ajuste específico para jugadores presentes en `game_players`**, sin abrir el mismo derecho a invitados ajenos.
3. **Vista TV**: el componente actual `Stage` es un lobby. Cambiar solo el handler `onStart` y renderizar una vista de partida provisional reutilizando identidad visual existente. La lógica del juego no debe residir en `useState` sin estado persistido en servidor.
4. **Heartbeat del anfitrión**: sigue cada 60 s; la sesión en `playing` no debe caducar por una recarga breve.
5. **Sala cerrada durante playing**: documentar si `close_room` termina la partida; para 3A, cerrar sala detiene recuperación y las vistas deben mostrar sala cerrada.
6. **Realtime**: usar `room_changed` y refresco cada 15 s, no depender de Broadcast como única fuente de verdad.

## Pruebas necesarias antes de fusionar 3A

- 7 conectados: inicio denegado por servidor. 8 conectados: una partida. 16 conectados: una partida con 16 filas. Un 17.º no entra.
- Dos clics concurrentes: mismo `game.id`; ninguna fila duplicada. Un invitado no puede iniciar partida, ni conocer su lista de participantes.
- Dos móviles recargan tras inicio y recuperan identidad + pantalla sin poder entrar como jugadores nuevos.
- Jugador ausente durante más de 10 minutos recupera **su participación congelada**, nunca crea otra plaza.
- Otro UID con el código correcto no ve contenido del juego.
- Recarga del anfitrión conserva código y partida. Llamadas HTTP fallidas y reconexión no generan nueva.
- Sin alteración del esquema ni las funciones de votación: esta etapa **no debe simular un juego completo**.

## Secuencia de trabajo

1. Codex revisa este contrato y señala ajustes técnicos imprescindibles.
2. ChatGPT crea y aplica una migración **nueva, versionada** que no reescriba la migración de fase 2.
3. Codex implementa React en una rama nueva y comprueba con identidades independientes; PR en borrador hasta validación.
4. Tras la prueba de TV y móviles, se fusiona 3A. Entonces comienza 3B (preguntas y respuestas).
