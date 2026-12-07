# Adria Game — Reglas operativas del motor (fase 3, v0.1)

> Los límites históricos de participantes de este documento quedan sustituidos por la [decisión de aforo libre](CAMBIO_AFORO_LIBRE.md).
 
Estado: **decisiones propuestas para la primera implementación jugable; validar con el propietario antes de considerar definitivos los cambios de jugabilidad**. Este texto complementa `docs/DOCUMENTO_MAESTRO.md` y `docs/CONTRATO_MULTIJUGADOR.md`; no reemplaza el diseño visual ni cambia las tablas existentes por sí mismo.

## Reglas para la primera implementación

1. **Participación:** de 8 a 16 personas conectadas al iniciar. `start_game` fija una lista inmutable de participantes y es exclusiva del anfitrión. Durante la partida, el QR permite recuperar la sesión existente pero no incorpora jugadores nuevos; las plazas no se reasignan entre rondas.
2. **Formato:** tres rondas, tres respuestas/preguntas por jugador **en cada ronda**; cada pregunta tiene 45 segundos de respuesta, con plazo calculado en servidor. Cada pregunta es distinta dentro de una partida y se comparte únicamente entre los dos autores de su duelo. El catálogo debe admitir al menos 72 preguntas distintas para 16 jugadores y ampliarse hasta ~500 sin alterar el esquema.
3. **Números impares — «La casa»:** un único duelo de jugador humano contra respuesta preescrita de «La casa» por ronda impar; los otros enfrentamientos son entre dos humanos. Así nadie pierde una de sus tres oportunidades. En las tres rondas, el papel de rival de «La casa» se asigna a **tres jugadores humanos distintos**. La respuesta de «La casa» se fija al crear la partida, proviene de una pregunta preparada para ese modo, no figura en la clasificación y no es generada al vuelo por IA. Durante el voto no se revela qué opción corresponde a «La casa»; se revela al cerrar la votación. El humano de ese duelo no puede votarlo. Con 9 jugadores: 14 duelos/ronda; con 15: 23 duelos/ronda.
4. **Tandas:** hasta 3 duelos simultáneos en la TV. Cada jugador ve en su móvil los duelos de la tanda que puede votar, secuencialmente; una misma persona puede votar los duelos ajenos, pero nunca el propio. **45 segundos por tanda de votación**, con vencimiento común de servidor para esos hasta tres duelos. Una respuesta por jugador y duelo; los votos ausentes son abstenciones y no se cuentan. El voto es irrevocable una vez aceptado.
5. **Puntuación ordinaria:** más votos válidos = 1000 puntos al autor ganador; igualdad con **al menos un voto válido en total** = 500 puntos para cada autor humano; derrota = 0. En la tercera ronda, multiplicar por 2 los puntos que recibe cada jugador. «La casa» nunca acumula puntos.
6. **Respuestas no presentadas:** si solo uno de los dos autores entrega una respuesta válida dentro del plazo, ese autor gana **por incomparecencia** (1000 puntos, x2 en ronda 3) y no se abre votación para ese duelo. Si ambos incumplen, ambos reciben 0. En el duelo contra «La casa», su respuesta ya existe: si no responde el humano, recibe 0. Un envío fuera de plazo, vacío o duplicado se rechaza; la TV no inventa respuestas en nombre de personas.
7. **Cero votos:** si existen ambas respuestas pero nadie emite un voto válido, el duelo queda **sin decisión**, 0 puntos para ambos. No se computa un empate 500–500 por ausencia total de votos. Los autores no pueden votar el duelo propio.
8. **Empate final:** igualdad de puntos implica **puesto compartido**, sin desempate oculto ni pregunta adicional automática. La clasificación usa rangos de competición (1.º, 1.º, 3.º); adaptar la representación del podio para mostrar a todos los empatados en posiciones de podio. No se fuerza un ganador artificial.
9. **Tiempo y recuperación:** plazos y versión del estado solo en servidor. La TV puede solicitar el cierre/avance mediante RPC; la RPC debe comprobar elegibilidad, plazo y versión, ser idempotente y no aplicar dos veces los puntos. La pausa congela los plazos; la reanudación los recalcula en servidor. Tras recargar, recuperar la fase real sin reiniciar luces ni reloj.
10. **Ausencias durante la partida:** la lista de participantes no cambia, aunque alguien pierda conexión. Podrá recuperar su identidad y su mando desde el QR; si pierde un plazo aplica la norma de incomparecencia/abstención, no se detiene el juego indefinidamente.
11. **Autorización:** únicamente la TV anfitriona puede iniciar, pausar, reanudar y pedir avance. `get_game_view` debe filtrar preguntas, respuestas, autoría y votos según la fase y el UID. Nadie puede revelar una respuesta antes del momento correspondiente, votar duelos propios, alterar puntuaciones, emitir respuestas ajenas o ver la identidad de quien votó.
12. **Transición de sala:** las RPC de entrada existentes distinguen lobby y partida. Una nueva alta se deniega cuando `rooms.status='playing'`, pero la recuperación de un UID previamente inscrito **sí** debe funcionar, mediante función de acceso autorizada para jugadores de esa partida. Nunca abrir arbitrariamente `get_joinable_room` a personas ajenas ni usar un código QR como token de administrador.
13. **Secuencia visual:** parrilla con cinco luces rojas, respuestas, tandas de votación, revelaciones, clasificación tras cada ronda y podio al final; Bruno y Vega se integran después de validar los flujos funcionales. No rediseñar el lobby ni alterar las rutas de TV/móviles.

## Ejemplos de reparto y pruebas del contrato

- 8 jugadores: 24 respuestas por ronda = 12 duelos humanos, 36 preguntas distintas para 3 rondas.
- 9 jugadores: 27 respuestas humanas + 1 respuesta «La casa» por ronda = 14 duelos; rotar «La casa» entre 3 personas diferentes durante las rondas.
- 15 jugadores: 45 respuestas humanas + 1 «La casa» por ronda = 23 duelos.
- 16 jugadores: 48 respuestas humanas por ronda = 24 duelos, 72 preguntas distintas en toda la partida.
- Probar de 8 a 16: exactamente tres asignaciones humanas por jugador y ronda, nadie se enfrenta consigo mismo, ningún duelo contiene dos veces al mismo autor, solo 1 duelo de casa en rondas impares y 0 en rondas pares.
- Probar expiración de respuestas y votos, cero votos, empate positivo, simultaneidad de voto/avance, doble clic del host, recarga de la TV, desconexiones y restricciones de acceso con JWT diferentes.

## Orden de trabajo

**Paso 3A:** introducir `games`, `game_players`, `start_game` y `get_game_view`; conectar el botón de inicio y probar la recuperación desde TV y móviles. No añadir todavía preguntas, votos ni nueva decoración.

**Paso 3B:** catálogo pequeño y asignación de duelos; `submit_answer` con 45 segundos y permisos de visibilidad.

**Paso 3C:** `cast_vote`, `advance_game`, cierre idempotente y puntuación, inicialmente una tanda/duelo; luego tres simultáneos.

**Paso 3D:** completar tres rondas, parrilla de salida, clasificación, podio, Bruno y Vega, y pruebas de partidas pares/impares.

**Coordinación:** Codex prepara código/PR y revisa contrato; ChatGPT aplica migraciones versionadas de Supabase una vez revisadas. Ningún ajuste de backend o motor se da por desplegado por la mera existencia de este documento.
