# Adria Game — Contrato de datos multijugador (propuesta v0.1)

Estado: **diseño, no implementado**. Fecha: 7 diciembre 2026.
Fuente de producto: `docs/DOCUMENTO_MAESTRO.md`; corrección del flujo principal: `AGENTS.md`.
Objetivo: que la TV abra en `/`, cree o recupere automáticamente su sesión y muestre un QR real; 8–16 móviles se unan con nombre y avatar, vean la espera y aparezcan en el escenario en tiempo real. **Sin implementar preguntas, duelos, votos ni puntuaciones todavía.**

## Principios

- La TV es anfitrión; los móviles son mandos. No hay menú de crear/unirse a salas. El QR apunta a `/play/:code`.
- El código público de seis caracteres es un localizador, **no una contraseña ni una prueba de ser anfitrión**.
- Sin correo ni contraseña para usuarios: evaluar **Supabase Auth con inicio de sesión anónimo**, que crea un UID por navegador. El nombre y avatar no acreditan identidad. Los usuarios anónimos de Auth utilizan el rol SQL `authenticated`, diferente al rol `anon`.
- La TV ha de conservar su sesión de Auth y el identificador de su sala, recuperando estado desde servidor al recargar; la recuperación no depende de contadores falsos de localStorage.
- Los permisos reales, cupos, roles y cambios de estado se validan en backend; Realtime transmite novedades, **no es fuente de verdad**.
- Una sala nueva empieza con **0 jugadores reales**, no los 7 del prototipo.

## Entidades mínimas propuestas

### `rooms`
- `id uuid PRIMARY KEY` identificador interno; `code text UNIQUE NOT NULL` código QR aleatorio de seis caracteres, con reintento de colisión.
- `host_user_id uuid NOT NULL` referencia a `auth.users.id`, propiedad exclusiva del anfitrión.
- `status text` acotado a `lobby | playing | finished | closed`; fase 2 sólo usa `lobby` y `closed`.
- `created_at timestamptz`, `updated_at timestamptz`, `closed_at timestamptz nullable`.
- Una sesión de Auth del anfitrión puede poseer salas históricas; la TV recupera una sala activa propia en lugar de crear una nueva. Definir índice para restringir según política de salas activas.

### `players`
- `id uuid PRIMARY KEY`, `room_id uuid NOT NULL REFERENCES rooms(id)`, `user_id uuid NOT NULL` referencia a Auth.
- `display_name text NOT NULL` (1–24 caracteres tras recortar y validar), `avatar_id text NOT NULL` validado contra catálogo permitido, `joined_at timestamptz`.
- `status text` acotado a `active | disconnected | removed`; `last_seen_at timestamptz` sirve a la recuperación/presencia.
- Índice único lógico `(room_id,user_id)`: una persona/navegador no crea otra plaza al repetir el formulario ni al refrescar.
- No usar nombres ni avatares como identidad de seguridad. Las expulsiones no se revierten automáticamente al reconectar.
- Distinguir participantes **inscritos** de conexiones momentáneamente desconectadas, para que una caída breve no libere plaza ni duplique el jugador.

### `avatars` (alternativa)
Para la fase 2, el catálogo actual puede mantenerse versionado en código y validarse en el backend con una lista explícita de IDs aceptados; no es necesario una tercera tabla si evita duplicar la fuente de verdad. Se ampliará a 30 avatares después.

## Operaciones de negocio / contrato de cliente

| Operación | Actor | Entrada | Resultado y reglas |
|---|---|---|---|
| `ensureHostRoom()` | TV autenticada anónimamente | sesión Auth | Recupera sala propia en `lobby` o crea una sola sala con código único en una operación segura; devuelve `roomId,code,status` |
| `getJoinableRoom(code)` | móvil autenticado anónimamente | código QR | Devuelve sólo metadatos mínimos públicos; nunca `host_user_id` ni credenciales |
| `joinRoom(code,name,avatarId)` | móvil autenticado anónimamente | datos validados | Inserción atómica, bajo bloqueo transaccional de la sala, máximo 16 plazas; idempotente para `(room_id,user_id)` |
| `getMyPlayer(roomId)` | móvil | sesión Auth | Devuelve sólo su registro y estado para reanudar |
| `listRoomPlayers(roomId)` | TV dueña / jugadores de la sala | id sala | Devuelve jugadores visibles de esa sala, sin información sensible |
| `removePlayer(roomId,playerId)` | sólo TV dueña | IDs | Marca `removed` de forma segura; no permite expulsiones por otros jugadores |
| `closeRoom(roomId)` | TV dueña | ID | Cierra y bloquea ingresos; definir limpieza posterior |
| `subscribeRoom(roomId)` | participantes autorizados | ID | Realtime notifica cambios; tras reconexión hacer lectura completa del estado |

**Importante:** una operación `joinRoom` con `SELECT COUNT(*)` + `INSERT` ejecutados por separado desde el navegador puede superar 16 por carreras. El cupo debe garantizarse **en una única transacción de servidor** (bloqueo de fila de `rooms` o estrategia equivalente) con idempotencia. No conceder acceso directo a alterar `host_user_id`, `room_id`, `user_id`, `status` ni fechas sensibles.

## Reglas de seguridad

1. RLS habilitado en TODAS las tablas `public` desde su creación; permisos SQL mínimos. No permitir `SELECT true` sin filtrar salas cuando revelaría datos de otras sesiones.
2. El anfitrión se identifica mediante `auth.uid() = rooms.host_user_id`; el jugador mediante `auth.uid() = players.user_id`; para leer participantes, comprobar pertenencia actual a sala o propiedad del host. No confiar sólo en el rol `authenticated`.
3. **No exponer el token del anfitrión** en QR, URL, logs o datos públicos. El QR lleva únicamente el código público.
4. Si se usan funciones privilegiadas/RPC para creación y unión atómicas, auditar su `SECURITY DEFINER`, `search_path`, comprobación obligatoria de UID, grants `EXECUTE` explícitos y límites; preferir arquitectura de mínimo privilegio y funciones no expuestas cuando se puedan usar. Cualquier RPC expuesta se trata como API pública potencial.
5. Protección contra reservas de plazas abusivas y generación masiva de salas: considerar limitación de peticiones, expiración e intentos de unión; Auth anónimo no garantiza una persona por dispositivo.
6. Realtime: no publicar información protegida; comprobar políticas de acceso, revocaciones y reconsultar al reconectar. No usar eventos enviados por cliente como instrucciones autorizadas.
7. Secretos server-side nunca en `VITE_*` ni Git. El frontend sólo usa `VITE_SUPABASE_URL` y clave pública (publishable o anon).
8. Confirmar configuración de **Anonymous Sign-Ins** de Supabase Auth antes de implementarlo. No basta con publicar la clave `anon`: eso no es un usuario anónimo autenticado.

## Decisiones de comportamiento para implementar como propuesta (pendientes de validación)
- Aforo: cuenta plazas inscritas no expulsadas; un desconectado conserva su plaza durante una ventana de reconexión definida. La UI distinguirá inscritos y conectados.
- Inicio: sólo la TV puede dar la orden y sólo cuando haya al menos 8 jugadores habilitados. Antes de programar arranque de ronda, concretar si se requieren 8 **conectados** o 8 **inscritos**.
- Al refrescar TV: restaurar Auth/session y la sala del host, volver a suscribirse y releer estado.
- Al refrescar móvil: recuperar identidad Auth y su registro; no crear plaza adicional.
- Sala terminada o llena: mostrar mensaje claro, no permitir nueva inscripción.
- Incidencias de red: estado pendiente/reintento, no confirmar entrada hasta obtener respuesta real del servidor.
- La política de expulsados que quieran volver, reingreso después de cierre y caducidad de salas está pendiente.

## Plan de ejecución coordinado

1. Revisar y aprobar este contrato, especialmente Auth anónimo, recuperación de host y aforo/desconexiones.
2. Preparar migración SQL versionada en GitHub con `rooms`, `players`, constraints, índices, RLS y operaciones atómicas; revisar permisos y advisors. **No ejecutar migraciones sin coordinar ambos lados**.
3. Aplicar una migración controlada desde ChatGPT a Supabase, verificar estructura, políticas y comportamiento concurrente.
4. Codex integra cliente React/Vite, crea la sesión real en TV, QR, registro móvil y Realtime, ocultando o separando claramente controles demo.
5. Probar 2, 8, 16 y 17 móviles, duplicados por reintento, expulsiones, reconexión, refresco de TV y accesos no autorizados.
6. Sólo después incorporar PR a `main`.

## No incluido en esta fase
Preguntas, rondas, duelos, votos, puntos, cinco luces, Bruno y Vega, premios, motor de juego o rediseño visual completo. Estas funcionalidades tendrán contratos y migraciones posteriores.

Referencia técnica: Supabase RLS https://supabase.com/docs/guides/database/postgres/row-level-security y Supabase Auth anónimo https://supabase.com/docs/guides/auth/auth-anonymous.
