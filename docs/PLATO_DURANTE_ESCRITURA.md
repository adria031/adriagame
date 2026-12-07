# Plató durante la escritura

Depende de `20261208050000_personajes_reservas.sql`. Aplicar después
`20261208060000_plato_escritura.sql` cuando se coordine la entrega conjunta.
La firma de `get_match_view(p_code)` sigue siendo la misma. Los clientes
anteriores pueden ignorar los nuevos campos. Si el cliente nuevo recibe una
vista anterior, conserva la barra de progreso y las gradas sin estados de turno.

## Datos del plató

Solo la vista autorizada del anfitrión añade `match.writing` durante
`answering`:

- `activity` asigna a cada participante congelado un estado
  `pending`, `complete` o `neutral`. La proyección usa las asignaciones del
  turno activo y la existencia de las respuestas confirmadas. La presencia
  de red se muestra aparte, así que desconectarse no cambia la asignación.
- `standings` contiene identificador, puesto y puntos públicos de cada
  participante según la clasificación oficial. React asocia estos datos con
  el nombre y la apariencia del participante congelado.
- Durante la clasificación de las rondas 2 y 3, `previous_ranks` permite
  comparar con el puesto oficial de la ronda anterior incluso tras recargar.
  Los movimientos se indican con flecha, distancia y una transición breve.
  La posición mostrada sigue siendo la del servidor.

Los mandos conservan su proyección anterior. El cambio no consulta el texto de
las respuestas para dibujar focos ni añade datos de votantes a las vistas.
La TV sigue usando Realtime para releer el estado y el mecanismo de avance
existente para solicitar la siguiente etapa cuando el servidor confirma que
terminó todo el turno.

El marcador lateral muestra cuatro posiciones por página. La clasificación
grande y la paginación de las gradas se conservan. Se respeta tanto la
preferencia de movimiento reducido como el ajuste del anfitrión. La integración
de Auth, Realtime y pantallas físicas queda para la vista previa conjunta.
