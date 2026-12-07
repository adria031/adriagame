# Adria Game · Auditoría y plan de rediseño

**Propuesta para revisión.** Base auditada: `032f691` de la PR #14. El recorrido cubre el plató y los mandos desde el QR hasta el podio.

## Diagnóstico

Adria Game ya tiene recursos para sentirse como un concurso. El estudio iluminado, los avatares, el QR escénico y la estructura de duelos son una base reconocible. El problema es que, al empezar, la acción se desplaza a un panel que conserva la misma forma para escribir, votar, revelar y clasificar. El QR y los avatares mantienen una columna lateral mientras la pregunta y las respuestas compiten por espacio. En el móvil se repiten la marca, el retrato y el encabezado genérico por encima del contenido que necesita atención inmediata. En la captura de TV a 1280×720, el QR durante la partida se superpone a su propio rótulo y parte del veredicto queda recortada dentro del panel. En el móvil, el tercer remate y la confirmación quedan más abajo en el recorrido. Estos fallos tienen prioridad sobre añadir efectos.

La propuesta es que **cada fase tenga un foco escénico claro en TV y una acción clara en el móvil**. React puede resolver la mayor parte del cambio con el estado disponible. Los plazos, las opciones visibles, la identidad de autores y la puntuación seguirán llegando de Supabase.

## Evidencia del estado actual

Capturas de Chromium local en TV 1280×720 y mando con formato iPhone emulado. Se usaron tres participantes y RPC simuladas para recorrer y fotografiar las fases, incluida la final. Las capturas son de la interfaz de la PR #14. Los datos y plazos de la prueba visual son ficticios. El QR de las imágenes apunta al entorno local.

![Nueve momentos del plató actual, de sala de espera a podio](capturas-experiencia/tv.webp)

![Ocho estados del mando actual, de entrada a clasificación final](capturas-experiencia/movil.webp)

## Recorrido y propuesta

### 1. Sala de espera

- **Hoy.** El estudio ya tiene profundidad, focos, música opcional y avatares animados. El QR domina como corresponde. El chiste, el contador, los ajustes y el aviso adulto quedan repartidos en zonas que compiten con la lectura «escanea → ya estás dentro → empieza».
- **TV.** Mantener QR grande con zona blanca intacta y un solo mensaje de acceso. Corregir la superposición en la versión compacta del QR durante la partida. Colocar abajo el proscenio con avatares y el contador junto al botón de inicio. Mantener el contador total al paginar y señalar nuevas llegadas aunque el avatar entre en otra página. Conservar código de sala y acceso de recuperación. Al iniciar, el QR se recoge y queda disponible en ajustes o en una banda de sesión secundaria.
- **Móvil.** Compactar cabecera y entrada. Nombre, selector de avatar y aviso adulto antes de confirmar. Mostrar el avatar seleccionado junto al botón, con la confirmación posterior «Ya estás en el plató» y opción de editar. Distinguir sala cerrada, código inválido y conexión interrumpida con una acción concreta en cada caso.
- **Escena.** Iluminar brevemente la posición de cada llegada, sin desplazar a quien ya está sentado. Bruno da la bienvenida una vez; los chistes ocupan el mismo espacio de presentador cuando no hay avisos.
- **Dependencia.** React, estilos y composición. Las llegadas, el QR y la paginación ya existen. [Etapa de sala](../src/features/lobby/Stage.jsx#L31) · [Mando de entrada](../src/features/player/PlayerEntry.jsx#L217)

### 2. Entrada a partida y cinco luces

- **Hoy.** Las luces aparecen como una barra local en TV. El anfitrión congela la sala y enciende cinco luces a intervalos de 270 ms antes de pedir el cambio en Supabase. Durante ese tramo, el móvil puede seguir esperando y la secuencia completa apenas dura 1,35 s.
- **TV.** Fundido corto desde el lobby a la parrilla de salida. Atenuar el fondo y centrar las cinco luces, con la ronda en una banda superior. Bruno anuncia la salida en una frase; las luces se apagan juntas. Evitar destellos rápidos.
- **Móvil.** Mostrar «Ronda a punto de empezar» mientras se espera la primera pregunta. Mantener una pantalla estable para mando y tablet, con indicación textual cuando se reduzcan las animaciones.
- **Timing.** Probar de 2 a 3 s para una salida completa. Es una propuesta visual. La ventana de respuesta sigue empezando con la confirmación del servidor. Si las cinco luces deben coincidir exactamente en TV y móviles, hace falta una etapa de salida persistida con hora efectiva y recuperación al recargar.
- **Dependencia.** La salida escénica y la espera móvil se pueden hacer en React. La cuenta regresiva compartida requiere cambiar el contrato de partida. [Arranque actual](../src/features/lobby/HostLobby.jsx#L96)

### 3. Escritura y descanso

- **Hoy.** TV muestra una barra nativa y un contador. El plató mantiene espacio para QR y elenco incluso cuando la acción está en los móviles. En el mando, retrato y títulos empujan la pregunta y los controles hacia abajo. En la final se muestran tres campos y tres contadores, lo que aumenta la probabilidad de que el teclado tape el botón. El borrador vive en el componente.
- **TV.** Convertir el progreso agregado en el marcador principal del estudio, con tiempo, ronda y estado de pausa legibles a distancia. Mantener avatares como presencia de fondo. Cuando termina el último autor, mostrar un golpe visual breve antes de abrir el duelo, sin identificar a quien falta o mostrar borradores.
- **Móvil.** Pregunta y hora restante arriba. Área de escritura que crezca sin esconder el botón con el teclado abierto. Mostrar un contador junto al campo activo y un botón fijo dentro de la zona segura. En la final, distinguir los tres remates, conservar una sola confirmación y ayudar a saltar al siguiente campo. Mensajes claros para «enviando», «confirmado», «turno de descanso», «tiempo agotado» y «sin conexión». Mostrar el borrador local al volver a la misma pregunta, con caducidad por duelo y borrado en confirmación o cierre.
- **Timing.** Mantener el máximo de 45 s. Avisos discretos en los últimos 10 s y una señal más clara en los últimos 5 s; el color acompaña al texto. El móvil sigue el plazo del servidor y no pierde lo escrito durante interrupciones breves de red.
- **Dependencia.** React para diseño, teclado, borrador local y avisos. Recuperar un borrador en otro dispositivo necesitaría almacenamiento privado adicional y queda fuera de esta fase. [Progreso en TV](../src/features/match/MatchPanels.jsx#L125) · [Formulario](../src/features/match/MatchPanels.jsx#L151)

### 4. Duelo y voto

- **Hoy.** La secuencia de pregunta, A y B ya está sincronizada por el servidor, pero ocurre dentro del mismo panel. Durante la pregunta y la primera opción sobra espacio sin intención escénica. Los dos bloques del mando usan columnas estrechas; en la final hay hasta seis remates y votar puede exigir desplazarse. «Pausar» y «Continuar» comparten la jerarquía de botón principal del panel de TV.
- **TV.** Dar a la pregunta el centro del escenario y preparar dos zonas estables para A y B. Hacer entrar cada respuesta desde su lado y mantener las opciones alineadas cuando aparezca la segunda. Reservar altura para los remates nuevos sin mover los anteriores. Cuando el voto se abre, iluminar las dos zonas y presentar un rótulo claro con el tiempo. Llevar los controles del anfitrión a un área inferior estable y visualmente secundaria.
- **Móvil.** Una columna con A y B. Barra inferior de votación al confirmar la apertura desde Supabase, con botones rotulados y suficiente tamaño táctil. Mantener visibles los textos completos y vincular cada botón con su opción. Después de votar, dejar la confirmación junto a la elección. Autores y duelos sin votantes ven una indicación clara del estado, sin controles desactivados que induzcan a error.
- **Timing.** Animaciones de 180–350 ms dentro de cada etapa del servidor. Un sonido corto marca apertura y cierre. Evitar que una animación retrase botones o repita bruscamente al recargar. Mantener las opciones anónimas, incluida la identidad de La casa, hasta el resultado.
- **Dependencia.** React puede cambiar composición, animación y estados. Reducir las etapas persistidas o variar el tiempo de exposición por texto y ronda precisa coordinación con Supabase. [Vista de duelo](../src/features/match/MatchPanels.jsx#L78) · [Control de voto](../src/features/match/MatchPanels.jsx#L205)

### 5. Revelación

- **Hoy.** Los nombres, votos, puntos y ganador aparecen dentro de las mismas cajas que contenían las opciones. Hay resaltado del ganador, pero el foco queda disperso entre un borde, tres cifras y el texto de resultado. El botón «Continuar» exige al anfitrión intervenir tras cada duelo.
- **TV.** Silenciar el reloj y mostrar primero el veredicto con barras y cifras, después los nombres y los avatares. Quitar el recorte de nombres y puntuaciones en 720p antes de animar la revelación. Tratar victoria, empate, incomparecencia y ausencia de votos como resultados con mensajes distintos. Dos candidatos empatados reciben el mismo foco; los duelos sin votantes no llevan una barra ficticia. Vega aparece en revelaciones clave con una frase corta de humor negro.
- **Móvil.** Mostrar el resultado, señalar si ganó la opción votada y, para los autores, destacar los puntos ganados. Conservar el acceso al texto de ambas opciones sin desplazar el resumen inicial. Una reconexión lee el resultado directamente.
- **Timing.** Probar una revelación visual de unos 0,7–1,2 s y dejar que el resultado repose. El contenido debe quedar disponible inmediatamente para quienes prefieren movimiento reducido. Mejorar primero el botón del anfitrión con el texto «Siguiente duelo» o «Ver clasificación» si la vista autorizada ya permite distinguirlos. Una pausa de resultados y avance automático común requiere que el servidor controle esa etapa y recupere su reloj.
- **Dependencia.** Barras, texto y efectos sobre el resultado autorizado pueden salir de React. La proyección actual da nombres pero no identificadores de autor; para asociar avatares y el resultado personal con seguridad, añadir estos identificadores únicamente a la vista revelada. Los adelantos visuales nunca deben recibir información reservada. [Presentación actual del veredicto](../src/features/match/MatchPanels.jsx#L78)

### 6. Clasificación entre rondas

- **Hoy.** La clasificación entra como una lista de filas. La animación escalonada introduce filas, pero no cuenta quién adelantó o se mantuvo. A 17 o 25 participantes, el scroll dentro del panel es difícil de usar en TV.
- **TV.** Convertir la clasificación en una parrilla de salida pastel. Dar prioridad a los primeros puestos y a puntuaciones grandes con avatar y nombre. Mostrar grupos paginados y navegación de anfitrión para que todos tengan su momento. Mantener juntos los rangos compartidos cuando quepan y repetir el rango claramente al cambiar de página. Usar la posición como dato oficial del servidor.
- **Móvil.** Mostrar primero «Tu posición» y puntos, con una lista completa debajo. En grupos grandes, ofrecer un salto a la fila propia y conservar los empates como rangos compartidos.
- **Escena.** Bruno retoma la emisión y anuncia la siguiente ronda. Si ambas clasificaciones están disponibles en memoria, animar los desplazamientos. Tras recargar, mostrar la tabla con una entrada breve sin inventar posiciones previas.
- **Dependencia.** React puede paginar, destacar y animar con la vista actual. Mostrar saltos o puntos ganados por ronda de forma consistente tras una recarga requeriría recuperar el puesto o subtotal anterior desde Supabase. [Clasificación y podio actuales](../src/features/match/MatchPanels.jsx#L51)

### 7. Final y podio

- **Hoy.** El podio comparte panel con la lista completa. Las posiciones se distinguen con iconos, colores y altura, pero los premios se muestran de golpe y los nombres empatados se reúnen sin avatar propio en un bloque. Vega figura como una línea de texto.
- **TV.** Dar al podio la superficie principal, con focos convergentes y avatares junto a cada nombre. Bronce, plata y oro aparecen en orden de ceremonia cuando existen esos puestos. Mostrar a todos los ganadores que comparten posición. Con muchos empatados, paginar el grupo del mismo rango y conservar la clasificación completa. Celebración corta y un estado final estable para fotos o despedida.
- **Móvil.** Resultado personal con avatar y posición. Debajo, podio y clasificación completa. En solitario, tono de cierre personal; con empate, usar «Puesto compartido». El cierre no presenta a La casa como participante.
- **Timing.** Vega presenta el podio en una frase. Probar una ceremonia de 2–3 s con opción de omitir efectos. Al recargar se entra en el resultado estable. La música de celebración solo se reproduce si el anfitrión ha habilitado audio.
- **Dependencia.** React y recursos originales sobre la clasificación final existente. Sincronizar exactamente el paso de cada puesto entre todos los dispositivos requeriría etapas persistidas. [Componente de podio](../src/features/match/MatchPanels.jsx#L51)

## Ritmo y dirección del plató

El motor de concurso fija 2,5 s para cada descubrimiento. La TV añade una espera de 700 ms antes de pedir avances automáticos. Eso deja aproximadamente **9,6 s para abrir el voto en un duelo normal** y **22,4 s en uno final**, antes de latencia, votación o resultado. En un grupo de 25, las 50 presentaciones normales y las 13 finales suman casi 13 minutos solo de preparación del voto. Es una estimación a partir del código, sin cronometraje de partida real. Recortar animaciones CSS no recuperará ese tiempo mientras las etapas sigan fijadas en el servidor. [Transiciones del motor](../supabase/migrations/20261208040000_ritmo_concurso.sql#L245) · [Avance de TV](../src/features/match/MatchPanels.jsx#L112)

1. **Primero, composición y espera visible.** Dar peso a pregunta, opción o resultado según la etapa. Mantener una relación estable entre lo que se ve y lo que se puede hacer. Medir presentación, voto y veredicto por separado con partidas de 3, 8 y 25 participantes.
2. **Después, afinar tiempos del servidor.** Como punto de partida para la prueba, evaluar 1,5–2 s para situar una pregunta y 0,8–1,2 s entre descubrimientos de respuestas o remates cortos. Conservar las líneas anteriores visibles y dar más tiempo a textos largos. Medir la lectura a distancia y la recepción del estado antes de adoptar valores. Revisar la espera de TV con mediciones de rechazo por plazo, latencia y reintentos.
3. **Mantener recuperación fiable.** Los cambios visuales reaccionan a la versión vigente y no vuelven a animar desde el principio al reconectar. Las etapas cortas dependen del aviso privado; el sondeo de respaldo actual es de 15 s, suficiente para recuperar estado pero puede saltarse presentaciones intermedias si falla Realtime. Antes de reducir tiempos, medir con reconexión y valorar un refresco focalizado alrededor del límite de etapa. [Sincronización existente](../src/features/lobby/useRoomSync.js#L78)

### Bruno y Vega

- **Bruno** marca transición y reglas de la escena. Bienvenida, salida, vuelta de la clasificación y arranque de la final. Puede empezar como voz y rótulo animado de realización, más una silueta o retrato original cuando exista.
- **Vega** remata el resultado. Una entrada corta para casos memorables, empates y ceremonia final. El humor se apoya en situaciones del concurso, con un tono adulto y macabro. Las frases de sistema deben seguir siendo claras.
- Usar un lateral libre de la TV y subtítulos breves. En el móvil, conservar solo las instrucciones que afectan la acción. El volumen de música baja durante la voz si ambas están disponibles. Música, locuciones y efectos deben ser originales, optativos, y nunca retrasar una fase. Las entradas usan claves de ronda o duelo y no se repiten tras una recarga.

## Plan de entregas

| Prioridad | Entrega | Alcance |
| --- | --- | --- |
| P0 · Ajustes rápidos | Cabecera móvil compacta, controles de anfitrión separados, CTA visible con teclado, estados de espera y error, temporizador legible, QR sin superposición y veredicto visible en 720p | React y CSS |
| P1 · Plató y escenas | Composición diferenciada de lobby, escritura, pregunta, voto y veredicto. Carriles A/B, transiciones y tratamiento accesible de resultados | React y CSS |
| P1 · Clasificación y cierre | Parrilla paginada, puesto personal, podio con avatares y rangos compartidos, despedida estable | React y CSS con datos actuales |
| P2 · Presentación | Intervenciones de Bruno y Vega, subtítulos, efectos originales y mezcla con la música | Recursos y React |
| P2 · Ritmo medido | Ajustar exposición, coordinar luces compartidas y decidir si ofrecer avance automático de resultados | RPC y React; propuesta separada tras validar la puesta en escena |

## Criterios de aprobación de la implementación futura

- **TV:** revisar 1280×720 y 1920×1080 a distancia real. QR de lobby escaneable con un móvil físico. Pregunta, respuestas y reloj legibles. El anfitrión puede avanzar sin usar scroll para localizar los controles.
- **Mando:** revisar 360×640 y 390×844, Safari iOS y Chrome Android, con teclado abierto; revisar una tablet en vertical y horizontal. Es posible escribir el último remate, votar y recuperarse de una desconexión sin desplazamiento horizontal. Objetivos táctiles de al menos 44 px y foco visible.
- **Contenido extremo:** dos respuestas de 200 caracteres; seis remates de 200 en la final; nombres largos; 25 participantes y empate numeroso. Mostrar textos completos con continuidad o paginación legible cuando no quepan.
- **Ritmo y privacidad:** comprobar cierre por todos listos y por plazo, autor no elegible, reconexión durante una revelación y un voto ya confirmado. Verificar que clientes con y sin movimiento reducido reciben los mismos datos, sin identidad ni recuento anticipados.
- **Sesión de juego:** probar 1, 2, 3, 8, 17 y 25 participantes. Registrar mediana de tiempo desde pregunta a voto, esperas después de confirmar, intervenciones manuales y cuántas personas necesitan ayuda para entrar o votar. Evaluar primero contra el estado actual y acordar objetivos después de medir en dispositivos reales.
