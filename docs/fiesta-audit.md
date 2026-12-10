# Auditoría funcional y audiovisual de La Gran Fiesta

Base auditada: `be4f021` de `feat/fiesta`. Las verificaciones se realizaron en un entorno local. Los MP3, gráficos, tipografía y reglas de puntuación de los minijuegos se conservaron.

## Audio y sincronización

| Comprobación | Resultado |
| --- | --- |
| Inventario de locuciones | 81 nombres exactos del guion, 81 eventos alcanzables en la matriz de pruebas y 20 presentaciones con sus 20 llamadas de nombre. |
| Reproducción individual | Chromium cargó y reprodujo los 81 MP3 hasta su evento de fin. El lote usó audio descargado en memoria y velocidad de prueba de 4×. |
| Cola del presentador | En una revelación, con la petición de la segunda toma retrasada, la secuencia del ganador y su nombre terminó sin solaparse. Máximo simultáneo: 1. |
| Volumen de música | El navegador registró el objetivo de ganancia de 0,0704 a 0,01768 durante la voz (−12 dB), y el regreso a 0,0704 al terminar la cola. |
| Recarga | En la misma escena, después de la interacción requerida por el navegador, se reprodujeron 0 de las dos tomas ya iniciadas. |
| Duraciones | Se verificó con ffprobe que las colas caben en las ventanas automáticas propuestas, con un margen mínimo de 0,15 s en los escenarios comprobados. |

Se detectaron cortes verificables en la bienvenida larga (10,81 s para 9 s), reglas (23,46 s para 16 s) y final (11,47 s para 10 s, sin contar la frase opcional). Retratos y premios también podían cambiar antes de acabar su propia frase. Se preparó una migración de plazos para escenas de Fiesta y se sincronizaron los hitos visuales del desfile, premios y podio con el guion. `revancha.mp3` estaba huérfano. La nueva partida identifica cuándo es una revancha y lo activa.

La carga de dos URLs pendientes podía dejar que dos reproductores arrancaran en paralelo. Se serializó la carga y se recordó en el navegador qué tomas ya habían comenzado. También se corrigieron el bloqueo del botón de La Bola en lanzamientos posteriores del mismo móvil y la composición HTML inválida de las tarjetas de la final.

## Partidas y pantallas
La compilación de Vite pasó. La suite final registró 92 pruebas aprobadas y una omitida, la integración opcional que requiere un Supabase de pruebas.

PostgreSQL local, con los motores y RPC del repositorio y plazos acelerados por la prueba, completó Fiestas con 4, 6, 8 y 16 jugadores. Se incluyeron además los grupos de 3 y 12, el rechazo a grupos de 2, el acceso de anfitrión, el orden sin repetir modos, los tres minijuegos, estrellas, doble puntuación, Rebote, clasificación, empates, votos propios rechazados, final, premios y podio. El escenario de desconexión mantuvo la partida y la puntuación del ausente. El campeonato conservó estrellas y la revancha abrió una serie con cero.

Playwright capturó 64 pantallas con datos controlados. La TV se revisó a 1280×720 con 16 perfiles y a 1920×1080 con 8. Los mandos se revisaron a 360×740 y 390×844, con cuatro y seis perfiles respectivamente. Las comprobaciones de imágenes HTML y SVG, peticiones HTTP y consola terminaron sin incidencias en esa repetición. Se usaron pósteres y movimiento reducido en la inspección de capturas. Los vídeos y transiciones cuentan con comprobaciones de presencia en la suite; su acabado audiovisual en tiempo real no se verificó en la captura.

- [Capturas seleccionadas de TV](screens/fiesta-audit/fiesta-audit-tv.jpg)
- [Capturas seleccionadas de móvil](screens/fiesta-audit/fiesta-audit-mobile.jpg)
- [Datos de Playwright](screens/fiesta-audit/resultados.json)

## Valoración

Los motores completaron el recorrido con los tamaños solicitados y las correcciones están listas para una prueba familiar supervisada en un entorno de ensayo. Antes de dar por lista la versión publicada, queda por aplicar la migración junto con el cliente correspondiente y repetir una partida de principio a fin con TV y móviles físicos conectados al mismo backend. Ese ensayo debe incluir la pausa y el avance manual mientras habla el presentador, el gesto de desbloqueo del audio tras una recarga, las transiciones a velocidad normal y la recuperación con Realtime real. El avance manual puede interrumpir una locución al cambiar de escena. La simulación local y las capturas controladas no verifican esas condiciones.

No se ejecutaron migraciones en Supabase remoto ni se promovió un despliegue. Consumo de ElevenLabs: 0 créditos.
