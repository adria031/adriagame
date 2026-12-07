# Ritmo de concurso de Adria Game

La [ficha oficial de Quiplash 3 de Jackbox](https://www.jackboxgames.com/games/quiplash-3) confirma que los participantes responden a preguntas para enfrentarse de dos en dos, que otros jugadores y el público votan y que la final pide tres respuestas a una misma pregunta. La descripción pública consultada no permite verificar la fórmula, los multiplicadores, el número exacto de preguntas de cada ronda, los tiempos, los descansos ni el ritmo preciso de las revelaciones. Las reglas siguientes son las de Adria Game.

| Aspecto | Motor 3D original | Ritmo de concurso |
| --- | --- | --- |
| Preguntas por persona | 3 por ronda, 9 en total | 2 + 2 + 1, con tres remates independientes en la última |
| Emparejamiento | Tres turnos más un cuarto en grupos impares | Dos aristas de un ciclo por persona en las primeras rondas. En grupos impares, la arista que cierra el ciclo tiene un tercer turno. En la final se forman parejas y la persona sin pareja juega contra La casa |
| Presentación | Hasta tres duelos de la tanda en paralelo | Un duelo por pantalla con pregunta, A, B y voto. En la final aparecen tres remates por lado en etapas independientes |
| Escritura y voto | Los plazos de escritura y de voto se consumen completos | Máximo de 45 segundos por ventana activa. Se puede cerrar si el servidor verifica que terminaron todos los autores o votantes elegibles, respectivamente |
| Puntos | Escala ×1, ×1, ×2 | Escala propia ×1, ×2, ×3 sobre 1.000 por victoria y 500 por empate con votos válidos |
| Clasificación | Acumulada, con rangos compartidos | Se mantiene la misma clasificación por ronda y el podio con empates |

En solitario todos los duelos emparejan a la persona con La casa. Con dos personas se repite el enfrentamiento con preguntas distintas, sin electorado. Se mantienen los resultados por incomparecencia y los ceros cuando faltan votos. La casa carece de identidad de jugador y sigue sin recibir puntos. Los móviles ofrecen tres campos separados en la final y confirman los tres juntos. Una entrega incompleta se considera ausencia si vence el plazo.

## Supabase y compatibilidad

Aplicar primero `20261208030000_fase3e_voto_secuencial.sql`, cuyo contenido se comparte con la PR #13, y luego `20261208040000_ritmo_concurso.sql`. Si la primera ya se aplicó, omitirla. Las migraciones no se han ejecutado en Supabase desde esta rama. Se conservan las partidas y el formato con el que iniciaron. Las nuevas partidas guardan las reglas de concurso, el duelo actual y el número de remates visibles. Se añaden 24 preguntas finales originales que quedan separadas del catálogo de preguntas de texto libre. Una final con 25 participantes usa 13 de ellas. Con el catálogo actual, 48 es el mayor grupo que cabe en la ronda final. El producto no fija un tope de participantes.

Se mantienen las firmas públicas de `match_command`, `match_submit` y `get_match_view`. La entrega de la final usa un arreglo JSON de tres cadenas en `p_value`; PostgreSQL lo valida y guarda atómicamente. A cada móvil solo se le revela su pregunta de escritura y su propia confirmación. Durante la presentación, cada RPC devuelve únicamente los remates autorizados por la etapa vigente. Antes del resultado, los datos ajenos de autoría y votos quedan fuera de la vista. Los avisos Realtime siguen limitados a la sala.

El servidor mantiene la versión, el reloj y los controles de autorización. La TV solicita cada transición. Supabase acepta como máximo una transición por versión. Las pausas conservan el tiempo restante y los dispositivos recuperan la etapa en la vista tras recargar. El anfitrión confirma el paso al siguiente duelo después del resultado. Si alguien se desconecta, conserva su plaza; el plazo permite continuar si no vuelve.

## Pruebas

`node --test tests/*.test.mjs` incluye partidas completas de 1, 2, 3, 8, 17 y 25 participantes en PostgreSQL embebido. Usa cuerpos de RPC y migraciones reales, con Auth, avisos Realtime y tiempos de exposición simulados localmente. Queda por comprobar en la vista previa con Supabase real que TV y móviles reciban los avisos privados en las etapas cortas, así como el avance con escrituras concurrentes de distintos dispositivos.
