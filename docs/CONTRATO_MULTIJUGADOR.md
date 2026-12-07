# Adria Game — Contrato de datos multijugador (propuesta v0.1)

> Los límites históricos de participantes de este documento quedan sustituidos por la [decisión de aforo libre](CAMBIO_AFORO_LIBRE.md).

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

## Acuerdos operativos recomendados para fase 2 — revisión con Codex

Estas son **decisiones de implementación propuestas**, no cambios ya desplegados ni decisiones definitivas sobre el motor del juego:

1. **Mínimo para empezar:** 8 jugadores **conectados y habilitados**, no simplemente registrados. No activar todavía el inicio real de rondas; sólo reflejar elegibilidad en el botón de la sala.
2. **Máximo de plazas:** 16 jugadores registrados que no estén expulsados ni hayan agotado el plazo de reconexión. Una desconexión momentánea **no libera** su plaza.
3. **Presencia:** latido periódico desde el móvil (por ejemplo cada 20–30 s), con hora calculada en el servidor; considerar provisionalmente desconectado tras unos 60–90 s sin actividad, y conservar su plaza **10 minutos** desde la última actividad válida. Configuración centralizada, nunca depender del reloj del cliente. El servidor aplica la caducidad en una operación transaccional al consultar aforo o intentar entrar. Los valores son ajustables tras pruebas.
4. **Reconexión:** mismo UID conserva el mismo `player.id` y la plaza si aún existe; dos pestañas del mismo dispositivo no crean participantes duplicados. Un expulsado no puede entrar de nuevo en esa sala con el mismo UID; pérdida de almacenamiento/Auth implica pérdida de esa identidad, no una recuperación automática basada en nombre.
5. **Sala del anfitrión:** a lo sumo una sala activa por UID y una operación idempotente `ensureHostRoom()`. Persistir hasta cierre explícito o expiración de seguridad (propuesta: 12 horas sin actividad del anfitrión), permitiendo recuperar la TV al recargar.
6. **Editar perfil:** permitido sólo al propio jugador y únicamente durante la espera, validando nombre y avatar en servidor. No cambiar `user_id`, sala, estado de expulsión o fechas.
7. **Códigos de error estables:** `ROOM_NOT_FOUND`, `ROOM_CLOSED`, `ROOM_FULL`, `PLAYER_REMOVED`, `NOT_AUTHORIZED`, `INVALID_NAME`, `INVALID_AVATAR`, `SESSION_EXPIRED` y `RATE_LIMITED`. Codex debe mapearlos a mensajes claros, sin mostrar errores SQL sin filtrar.
8. **Auth anónima:** comprobar y, cuando se autorice, habilitar en el panel de Supabase la opción de inicio anónimo. No confundirla con la clave pública `anon`; cada dispositivo debe iniciar una sesión Auth con identidad propia. Las altas rápidas en la misma Wi‑Fi pueden topar límites; no modificar límites del proveedor sin comprobarlos.
9. **Realtime:** usar avisos mínimos autorizados por sala (preferiblemente Broadcast privado con permisos explícitos); después de cada aviso y reconexión consultar el estado autorizado del servidor. Evitar transmitir nombres/datos sensibles en eventos sin control de acceso.
10. **Privilegios:** mantener las operaciones que modifican afiliación, aforo y control de TV bajo funciones de servidor cuidadosamente auditadas, con permisos EXECUTE mínimos. RLS protege las lecturas y cualquier otra operación admitida desde el cliente. No dar acceso de escritura genérico a `rooms` o `players`.

### Criterios de aceptación antes de fusionar la fase 2
- Un TV crea sala vacía y muestra código/QR real; 2 móviles físicos aparecen en el plató sin recarga.
- Con 15 ocupantes, 2 intentos simultáneos permiten como máximo **uno**; un 17.º recibe `ROOM_FULL`.
- Volver a enviar el formulario o recargar no duplica jugadores; TV recupera código y ocupantes.
- La pérdida momentánea de conexión muestra estado transitorio y permite reconectar sin otra plaza; el tiempo de gracia se valida.
- Un UID ajeno no puede expulsar, cerrar, editar fichas ajenas ni leer participantes de otras salas.
- Toda la lógica persiste en servidor; los controles de demo dejan de gobernar el aforo real.

### Estado de implementación
Documento actualizado. **Sin tablas, migraciones, cambios de Auth o Realtime ni código multijugador aplicados todavía.**

## Alcance del producto confirmado por el propietario — uso familiar privado

**Decisión posterior (prioritaria):** Adria Game será un juego personal exclusivamente para el propietario y sus familiares/amigos invitados. **No se venderá, no se ofrecerá públicamente ni necesita funciones comerciales, cuentas de clientes o escala masiva.** Esta condición prevalece sobre cualquier suposición de producto público o comercial en documentos anteriores.

### Consecuencias para la fase 2
- Optimizar para simplicidad, coste mínimo y funcionamiento fiable con una única partida familiar a la vez (8–16 móviles más TV).
- Nada de pagos, suscripciones, panel comercial, usuarios registrados con correo, multiinquilino empresarial, moderación pública ni analítica comercial.
- Mantener la identificación técnica anónima por dispositivo si es necesaria para impedir votos duplicados, recuperar sesiones y distinguir anfitrión de jugador; no pedir cuentas visibles.
- Mantener una sola sesión de TV activa por identidad anfitriona; QR directo para invitados. Se aceptan controles operativos simples, pero nunca conceder a cualquier invitado la capacidad de expulsar, cerrar o alterar puntuaciones.
- **No confundir uso privado con URL privada:** una página alojada en Vercel puede ser accesible si alguien conoce la dirección. El QR sólo debe transportar una invitación/código público, no credenciales de administrador. Decidir posteriormente si basta con códigos de sesión efímeros y control del anfitrión o si requiere protección adicional de acceso.
- Conservar transacciones atómicas para el límite de 16, RLS en tablas públicas y claves secretas fuera del navegador; estas protecciones básicas no añaden una plataforma comercial.
- Preferir el diseño más simple verificable por encima de funciones complejas contra abuso público, sistemas sofisticados de caducidad o optimizaciones de gran escala.

**Estado:** cambio de alcance documentado; aún no se han aplicado migraciones ni modificaciones de Supabase.

## Contrato de integración v0.2 — firmas, respuestas y casos límite (7 diciembre 2026)

Esta sección **concreta las propuestas previas para preparar la implementación**, y prevalece sobre opciones anteriores que se dejaron abiertas. Aplicación familiar, sin cuentas visibles ni infraestructura comercial. No es una migración.

### Firmas SQL de RPC (parámetros nombrados)

Todas las funciones invocables por React devuelven un `jsonb` con `{ ok: true, data: ... }` o `{ ok: false, error: { code, message } }`. No transmitir mensajes internos de Postgres al navegador; los fallos inesperados también deben convertirse en error genérico y conservar detalle sólo en logs seguros. Las RPC que cambian estado son transaccionales y usan `auth.uid()`; **no aceptan un UID proporcionado por el cliente**.

| Firma propuesta | `data` al completar | Validación relevante |
| --- | --- | --- |
| `ensure_host_room()` | `{ room: { id, code, status } }` | Auth activo, idempotencia de sala anfitriona |
| `get_joinable_room(p_code text)` | `{ room: { id, code, status, occupied_count, max_players } }` | Código válido; sin identidad del anfitrión |
| `join_room(p_code text, p_name text, p_avatar_id text)` | `{ player: { id, display_name, avatar_id, status }, room: { id, code, status } }` | Nombre 1–24, avatar permitido, aforo atómico, expulsión prevalece |
| `get_my_player(p_room_id uuid)` | `{ player: { id, display_name, avatar_id, status } }` o `player:null` | `auth.uid()` y pertenencia a sala |
| `list_room_players(p_room_id uuid)` | `{ players: [{ id, display_name, avatar_id, status }], counts: { occupied, connected, max:16 }, room_status, server_time }` | Propietario TV o jugador vigente en esa sala |
| `heartbeat_player(p_room_id uuid)` | `{ player_status, server_time }` | Titular de plaza no expulsada; hora del servidor |
| `heartbeat_host(p_room_id uuid)` | `{ room_status, server_time }` | Sólo UID del anfitrión |
| `update_my_profile(p_room_id uuid, p_name text, p_avatar_id text)` | `{ player: { id, display_name, avatar_id, status } }` | Titular, sala en espera, validación de campos |
| `remove_player(p_room_id uuid, p_player_id uuid)` | `{ player_id, status:"removed" }` | Sólo propietario, expulsión duradera por UID |
| `close_room(p_room_id uuid)` | `{ room_id, status:"closed" }` | Sólo propietario |

Para consultas de existencia, devolver sólo los campos visibles; la RPC `get_joinable_room` es la única consulta permitida antes de adquirir plaza y nunca permite consultar la lista completa de jugadores. `list_room_players` representa participantes sin exponer `user_id`, `host_user_id`, tokens ni datos Auth. La TV obtiene `room_id` desde `ensure_host_room`, no a partir de un parámetro inseguro de URL.

### Política de presencia y aforo para probar

- Emisión de latido móvil cada **30 segundos**; conexión vigente si `server_time - last_seen_at <= 90 segundos`. La TV vuelve a consultar estado cada **15 segundos**, además de Realtime.
- La plaza cuenta como **ocupada durante 10 minutos** desde la última actividad válida, incluso si figura desconectado. Se calcula en base de datos. No hay necesidad de un proceso en segundo plano: `join_room` recalcula ocupación bajo bloqueo de la sala.
- Después de 10 minutos, el registro existente del mismo UID permanece para auditoría mínima pero **no ocupa plaza**. Si vuelve durante el lobby, el UID puede recuperar su `player.id` **sólo si hay hueco**; si la plaza fue ocupada por otro, devuelve `ROOM_FULL`. Si está expulsado, devuelve `PLAYER_REMOVED`.
- El jugador expulsado no recupera plaza aunque cambie nombre/avatar. Con Auth anónimo borrado, no se puede recuperar identidad sólo por el nombre, por lo que la prevención no equivale a bloquear a una persona maliciosa que genere otra identidad.
- El botón de comenzar sólo se mostrará disponible con **al menos 8 jugadores conectados** según el servidor; en esta fase no dispara el motor de rondas. Si se desconectan, la TV recalcula el estado.
- Una sala anfitriona se recupera mientras esté activa. Tras **12 horas sin actividad del anfitrión**, puede expirarse en una operación segura con tiempo de servidor; el cierre manual es inmediato. No crear una sala distinta en doble montaje de React ni dos pestañas del mismo UID.
- Se permite editar nombre y avatar en `lobby` sin cambiar identidad. Cada `user_id` aparece como máximo una vez en cada sala.
- `SESSION_EXPIRED` se reserva para **sesión de Auth ausente o inválida**. El cierre de sala es `ROOM_CLOSED`; vencimiento de plaza permite intentar reingreso sujeto al aforo y no obliga a recrear Auth. `ROOM_NOT_FOUND` es sala inexistente, `NOT_AUTHORIZED` para un UID que no pertenece y `RATE_LIMITED` para limitación de solicitudes.

### Seguridad técnica y Realtime

- Habilitar **Anonymous Sign-Ins** sólo cuando comience la implementación real. La clave `anon` del frontend no es por sí sola una sesión autenticada.
- Toda función invocable a través de la API debe **revocar EXECUTE a PUBLIC y anon** y otorgarlo sólo a `authenticated` según necesidad; comprobar `auth.uid()` dentro. No permitir escritura general a las tablas.
- Para RPC privilegiadas `SECURITY DEFINER`, fijar `search_path = ''`, usar nombres cualificados y comprobaciones explícitas; auditar las rutas para que ningún UID invoque acciones del anfitrión. La función no debe confiar en campos de autorización enviados por el cliente.
- RLS activado en `rooms` y `players`, restricciones para lecturas directas o revocación de acceso directo si todas las lecturas pasan por funciones auditadas.
- Canal privado `room:<uuid>`: el servidor envía únicamente avisos como `{ type: "room_changed", room_id }`, sin nombres ni avatares. Autorizar lectura en `realtime.messages` sólo al anfitrión de esa sala y jugadores vigentes. No permitir `INSERT` libre de mensajes desde clientes.
- Realtime se autoriza al conectar: una expulsión no invalida necesariamente de inmediato un socket ya autorizado. Por eso los mensajes son mínimos, las lecturas requieren autorización vigente, y la aplicación debe desuscribir las conexiones revocadas al detectar el cambio.
- Para uso familiar es suficiente el control básico por código QR y propietario Auth, pero **la URL de Vercel no se vuelve privada por sí sola**.

### Aprobación técnica pendiente

Antes de aplicar SQL, Codex y ChatGPT deben revisar que estas firmas y la lógica de ocupación son implementables sin filtrar datos entre salas. Crear migración versionada y probar RPC y RLS con identidades independientes. Supabase `public` sigue vacío en la última comprobación; **ningún esquema o ajuste de Auth se ha modificado**.

Fuentes técnicas: https://supabase.com/docs/guides/auth/auth-anonymous ; https://supabase.com/docs/guides/realtime/authorization ; https://supabase.com/docs/guides/database/postgres/row-level-security .
