# Personajes y reservas

El catálogo contiene 25 diseños humanos originales con identificadores estables. El selector usa retratos SVG provisionales, con giro en perspectiva y accesorios en una capa separada. Los retratos, accesorios y poses de reposo, saludo, risa, aplauso, sorpresa, victoria y derrota pueden sustituirse por recursos tridimensionales conservando los mismos identificadores. El plató usa reposo y saludo. El podio usa victoria o aplauso. Las demás poses están disponibles para escenas futuras.

## Contrato de la sala

- `get_joinable_room` anuncia la capacidad `character_selection`. Un servidor anterior mantiene el selector clásico.
- `get_room_characters(p_code)` devuelve los identificadores habilitados y quién ocupa cada personaje en el lobby. Un visitante autenticado que conoce el código ve nombres de pantalla, sin UUID de jugadores ni datos de partida. La pantalla consulta la disponibilidad cada cuatro segundos mientras se elige o edita.
- `choose_room_character(p_code, p_name, p_character_id, p_accessory_id)` incorpora o actualiza el perfil de la identidad autenticada. La selección en la galería es provisional hasta que esta RPC confirma. Se reutilizan las reglas de sala, nombre, expulsión y recuperación. El bloqueo de la sala y un índice único parcial impiden reservar dos veces el mismo personaje.
- Cambiar de personaje o ser expulsado libera la elección anterior. En el lobby, tras diez minutos sin renovar presencia, la elección vuelve a estar disponible y se libera cuando otra persona la reclama. Si el mismo jugador vuelve antes de que se la reasignen, puede reservarla de nuevo. Una sala cerrada no admite reservas.
- Al iniciar se guarda una copia del personaje y accesorio en `game_players`. Las gradas, la clasificación y el podio usan esa copia. Una desconexión durante la partida no devuelve su personaje al catálogo. La reserva vive en el perfil de sala; una futura Revancha o Campeonato deberá reutilizar la sala y las identidades para conservarla. Esos modos no forman parte del bloque.
- Los perfiles antiguos conservan su avatar y pueden pasar al catálogo nuevo al editar. Los clientes anteriores pueden seguir utilizando avatares de legado, sin reservar personajes del catálogo. El cliente nuevo deja de ofrecer personajes cuando se agotan los disponibles.
- Para ampliar el catálogo, añadir un identificador en la tabla privada y su representación en el cliente mediante una entrega compatible. Las reglas de asignación no dependen de que haya exactamente 25. No reutilizar identificadores ni eliminar entradas ya usadas en partidas.

## Entrega conjunta

Aplicar `supabase/migrations/20261208050000_personajes_reservas.sql` después de `ritmo_concurso` cuando se coordine la entrega. La migración es aditiva para los perfiles y las partidas guardadas. Se conservan las firmas de las RPC existentes y la lógica de puntuación. Las notificaciones privadas siguen enviando solo el identificador de sala. Verificar el selector, el bloqueo de dos móviles independientes, la recuperación de Auth y la actualización de TV con el Supabase de la vista previa. Este bloque se prueba en local.
