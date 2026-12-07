# Adria Game — Contrato de implementación 3B (preguntas y respuestas)

> Los límites históricos de participantes de este documento quedan sustituidos por la [decisión de aforo libre](CAMBIO_AFORO_LIBRE.md).

Fecha: 7 de diciembre de 2026. **Propuesta de implementación para revisión de Codex; no es una migración aplicada ni cambia la partida de producción.**

Fuentes de producto: `docs/DOCUMENTO_MAESTRO.md` (secciones 6–8), `docs/REGLAS_MOTOR_FASE3.md` y la implementación vigente de 3A. La TV sigue siendo anfitriona en `/`; los móviles son mandos en `/play/:code`. No modificar el acceso por QR, el lobby, el registro, la autenticación anónima ni los permisos existentes.

## Dirección creativa aprobada: humor negro para adultos

**Decisión del propietario (posterior al primer contrato):** Adria Game debe centrarse en humor negro, incómodo, salvaje, sarcástico y descarado para un grupo privado de adultos. No se busca un catálogo neutro, infantil ni de chistes blancos. El juego **H.D.P.: Hasta Donde Puedas** sirve como referencia del tono atrevido de los juegos de cartas de adultos, **no** como fuente para reproducir sus textos, preguntas o tarjetas. Diseñar material y personalidad originales de Adria Game.

- El enunciado debe **provocar respuestas oscuras**, no hacer ya toda la gracia. Preferir completar frases abiertas con remate libre, dilemas macabros y situaciones socialmente incómodas.
- Territorios creativos: funerales y testamentos, herencias, trabajos de dudosa ética, hospitales ficticios, mala suerte, secretos familiares, parejas tóxicas, divorcios, accidentes absurdos, supersticiones, negocios turbios, personajes desastrosos, tabúes sexuales entre adultos y situaciones grotescas ficticias.
- Admitir irreverencia y lenguaje vulgar cuando resulte natural. Evitar el tono moralizante o la obligación de convertir todo en una broma amable.
- No convertir identidades protegidas en el blanco de mensajes de odio, ni incluir explotación sexual de menores, amenazas creíbles o instrucciones para hacer daño. La libertad cómica no exige esos elementos.
- No asumir que todas las edades son adultas por el carácter familiar del proyecto: **mostrar advertencia clara «Humor negro · Solo adultos»** antes de participar y evitar activar este contenido para menores.
- Añadir metadatos de contenido para que el catálogo pueda evolucionar: `tone='dark'` y `intensity` (por ejemplo 1–3), conservando categoría, tipo y publicación. La experiencia objetivo es intensidad alta, sin crear por defecto un modo infantil.
- El lote de 12–20 preguntas del piloto **debe reflejar este tono** desde el principio. Por ejemplo, enunciados originales:
  1. «La peor frase para poner en tu lápida sería…»
  2. «Mi familia descubrió que el testamento tenía una cláusula que decía…»
  3. «Lo último que quieres oír del médico antes de operarte es…»
  4. «La empresa decidió sustituir el departamento de recursos humanos por…»
  5. «En el funeral hubo un silencio incómodo cuando alguien gritó…»
  6. «El regalo de boda más inquietante que puedes recibir es…»
  7. «La peor contraseña que podría tener una funeraria sería…»
  8. «Mi ex apareció en la reunión familiar con una camiseta que ponía…»
- No implementar un generador de IA ni consumir APIs para preguntas durante partidas: contenido curado, original y guardado en Supabase.

## Objetivo del primer incremento jugable

La primera demostración de 3B será **un duelo de respuestas real entre dos participantes** que ya pertenecen a una partida iniciada, sin votos todavía. Una pregunta original aparece exclusivamente en sus dos móviles, ambos disponen de **45 segundos medidos en Supabase**, cada autor escribe y confirma su propia respuesta y la TV solo ve el progreso agregado (por ejemplo `1/2 respuestas recibidas`). Tras vencer el plazo, la TV puede ver las respuestas cerradas en una vista provisional; la presentación pública A/B y votaciones vendrán en 3C. Ninguna respuesta anticipada se filtra a otros móviles ni a la TV.

No confundir esta prueba controlada con una ronda completa: la regla final sigue siendo tres preguntas por jugador y por ronda, tres rondas, emparejamientos sin autoduelo, hasta tres duelos simultáneos en votaciones y un duelo especial «La casa» por ronda cuando el número de jugadores sea impar.

## Modelo propuesto para revisar (sin ejecutar todavía)

1. `questions`: identificador UUID, texto original, categoría, nivel de humor, tipo de respuesta, publicación, fecha de creación y `house_answer` opcional para «La casa». La frecuencia de uso se calculará en consultas de los duelos, no mediante un contador mutable.
2. `duels`: partida, ronda, turno de respuesta, pregunta asignada, dos puestos/autores (el segundo podrá ser «La casa» en partidas impares), estado, plazos y orden futuro de tanda. Guardar una copia inmutable del texto de la pregunta y, si aplica, la respuesta de «La casa» al asignar. Índice único para impedir repetir una pregunta dentro de una misma partida.
3. `answers`: duelo, autor jugador, texto validado, instante de entrega; único por duelo y autor. No admitir actualizaciones después de confirmar. `house_answer` podrá representarse mediante la copia fija del duelo, no fingiendo un usuario real.
4. Si `games.status` solo permite `starting` en la migración anterior, **ampliar expresamente** su restricción para incluir `answering` y los posteriores estados previstos antes de introducir transiciones. No eliminar la seguridad ni confiar en cambios directos desde React.
5. Tablas nuevas con RLS habilitado, acceso directo revocado a `anon` y `authenticated`, RPC auditadas `SECURITY DEFINER` con `search_path=''`, autorización explícita basada en `auth.uid()`, y permiso `EXECUTE` únicamente a `authenticated` para endpoints públicos.

## RPC mínimas

- `start_answer_demo(p_game_id uuid)`: solo TV anfitriona y solo desde `starting`; asigna **una pregunta publicada** a dos jugadores distintos de la foto congelada, con orden estable que permita verificar los resultados. Es idempotente: reintentar no crea otro duelo ni reinicia el reloj. Fija `phase_started_at`, `phase_deadline=clock_timestamp()+interval '45 seconds'` y aumenta `phase_version`. No utilizar el reloj del navegador para autorizar entregas.
- `get_game_view(p_code text)` (ampliación compatible): para cada autor devuelve únicamente **su pregunta y estado de envío**, con ID del duelo, plazo y `server_time`; para otros participantes y TV devuelve progreso agregado sin texto de pregunta ni respuesta antes del cierre. Preservar todas las propiedades de 3A.
- `submit_answer(p_duel_id uuid,p_text text)`: confirma una sola respuesta válida por autor asignado, dentro del plazo según `clock_timestamp()`. Rechaza texto vacío, excesivo (propuesta: máximo **200 caracteres Unicode**) y el segundo envío; ante pérdida de conexión puede devolver una confirmación segura del envío previo si el texto coincide exactamente. No permitir que el anfitrión responda en nombre de otros.
- `close_answer_demo(p_game_id uuid)`: solo TV anfitriona y solo al vencer los 45 segundos, salvo que ambos autores ya hayan contestado y el formato permita cierre temprano explícito. **Para este piloto preferimos no cerrar anticipadamente**, para que ambos tengan los 45 segundos completos. Idempotente con bloqueo/versionado; marca el duelo `closed` y expone las dos respuestas a la TV únicamente en una vista de revisión, sin comenzar todavía la fase de voto.

Codex debe analizar si estas firmas o campos necesitan mejoras de seguridad o concurrencia y proponer la migración exacta. El piloto puede reutilizar la estructura futura de duelos: **evitar tablas temporales que después deban eliminarse**.

## Experiencia de usuario

**TV**: tras el arranque 3A, un control discreto «Probar primera pregunta» visible solo para anfitrión. Durante los 45 segundos, barra de progreso `0/2` → `2/2` sin texto de respuesta ni revelación de nombres asociados a la pregunta. Al acabar, «Ver respuestas» abre la vista provisional cerrada. No sustituir el plató por una pantalla genérica.

**Móvil autor**: pregunta completa, campo de respuesta, cuenta atrás basada en `phase_deadline` y `server_time` del servidor, botón claro «Enviar respuesta», confirmación persistente «Respuesta enviada», recuperación tras recarga. Los demás participantes ven «Esperando tu turno» y nunca el texto privado.

**Temporización**: el frontend calcula un desfase aproximado frente al servidor para **mostrar** el reloj, pero el servidor decide si la respuesta se acepta; si queda fuera del plazo, devolver error específico y mostrar «Se acabó el tiempo». Realtime notifica el cambio sin incluir preguntas ni respuestas en el evento; hay refresco por consulta.

## Catálogo

Preparar entre **12 y 20 preguntas originales de humor negro para adultos**, principalmente completar frases con remate oscuro, incómodo o macabro; evitar depender de datos externos o API de IA. Para el piloto basta escoger una publicada sin repetición. Para llegar a 16 personas en tres rondas se necesitarán **72 preguntas distintas**, y el objetivo final es unas 500. Los textos deben revisarse antes de cargar en producción y se guardarán en una semilla SQL versionada.

## Seguridad y pruebas de aceptación

1. Un autor recibe únicamente la pregunta asignada; un tercer participante, el anfitrión o un UID ajeno no obtienen textos ni borradores de respuesta antes del cierre.
2. Dos autores responden por separado; un móvil no puede responder por otro, ni duplicar o modificar su respuesta confirmada.
3. Entregas a los 44 s y después de 45 s, reintentos, concurrencia, caída de red y recuperación por recarga.
4. `start_answer_demo` y `close_answer_demo` rechazados para jugadores y terceros; doble clic no crea duelos ni reinicia plazos.
5. La TV ve progreso real y textos solo cuando la fase está cerrada; ningún mensaje Broadcast envía texto de preguntas o respuestas privadas.
6. La demo convive con 8–16 participantes congelados y conserva la recuperación de 3A; los seis jugadores que no son autores en una prueba de ocho deben ver correctamente la espera.
7. Si no responde nadie, queda sin respuestas; si solo responde uno, queda registrada la ausencia del otro; **sin puntuación ni votos en 3B**.
8. Probar sin almacenar partidas ficticias permanentes en producción; no borrar salas reales de usuarios por error.

## Orden de trabajo acordado

1. Codex analiza el contrato y publica propuesta SQL en `docs/propuestas/`, en una rama con PR de borrador. **No ejecuta migraciones ni cambia React aún**.
2. ChatGPT revisa, versiona y aplica la migración en Supabase, y verifica permisos/funcionamiento sin dejar datos de prueba permanentes.
3. Codex implementa React sobre esa base y publica otra PR con pruebas reales de TV y dos móviles; ChatGPT revisa y fusiona.
4. Solo después se amplía de un duelo piloto al reparto completo por ronda, y se pasa a la fase 3C de votaciones y puntuación.
