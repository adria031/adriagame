# Reconstrucción visual de Respóndelo

Rama `feat/ui-rebuild`. [Vista previa de Vercel](https://adriagame-party-git-feat-ui-rebuild-adria031s-projects.vercel.app/). La rama tiene los despliegues automáticos desactivados y la vista previa se genera manualmente.

## Implementación

- Se retiraron `respondelo.css`, las hojas de la arena, los efectos y los pilotos, así como los componentes anteriores del plató, lobby, personajes y podio. También se retiraron los fondos y fuentes estáticos reemplazados y el inventario virtual de medios de Vite.
- La presentación vive en `src/ui`, con tokens Fredoka, módulos por superficie, adaptadores y un escenario de TV de 1920×1080 escalado con ResizeObserver. El contenedor móvil mide hasta 480 px. La ruta de TV conserva la creación y recuperación automáticas.
- Se organizaron los 41 recursos originales en `public/media` y se exportaron seis pósters JPEG. FFprobe confirmó H.264, 1920×1080 y 30 fps en los seis fondos. El fondo cambia cuando el segundo vídeo ya reproduce y conserva el primero mientras carga. La cortinilla WebM cambia la escena a partir de 0,9 s del clip y ofrece barrido plano para Safari, códec no compatible o error de carga.
- La pregunta, las posiciones A/B y las cajas de texto permanecen en la misma escena por duelo. Las dos imágenes se montan por tarjeta. El estado perdedor cambia la opacidad. Las zonas crema se verifican con `?debug=cards`.
- El catálogo móvil usa veinte nombres de archivo como IDs visuales. Los valores que envía el formulario siguen siendo los IDs habilitados que devuelve Supabase. Los cinco perfiles históricos tienen traducción visual explícita y pueden conservar sus reservas. No se requiere ni se preparó una migración.
- Los efectos reutilizan las señales Web Audio existentes, incluida la aparición de opciones. Los MP3 son opcionales en `public/media/voice` y el nivel de música baja 12 dB con una rampa de 300 ms mientras suena una locución. El repositorio todavía no contiene locuciones.

## Zonas seguras

| Recurso | Izquierda | Arriba | Derecha | Abajo |
| --- | ---: | ---: | ---: | ---: |
| Nube A y B, normal y gris | 19% | 23% | 81% | 68% |
| Bocadillo A y B, normal y gris | 19% | 23% | 81% | 68% |

El rectángulo de cada PNG de 1000×700 se comprobó también sobre los píxeles originales. Los ocho rectángulos quedan en el interior opaco claro. A conserva el rosa y la punta izquierda en móvil. B conserva el cian y la punta derecha. Las variantes grises conservan ambas orientaciones. En 360 px se amplió el espacio disponible para la tarjeta, manteniendo su aspecto y la zona segura. Se subió la corona para que no invada ese rectángulo.

## Validación

`npm ci`, `npm run build` y `node --test tests/*.test.mjs`. 57 pruebas superadas y una integración con Supabase de pruebas omitida por falta de credenciales de ese entorno. La suite ejecutó las RPC en Postgres local.

`CHROMIUM_PATH=/usr/bin/chromium node scripts/screens.mjs` genera las [94 capturas](screens/) con datos simulados. Se revisaron las seis resoluciones, la pregunta larga, palabra única, palabra continua de 120 caracteres, respuesta de 140 caracteres, tres remates, nombres largos y grupos de 3 y 8. La prueba compara el rectángulo y los píxeles de la zona segura de la tarjeta ganadora entre presentación, votación y veredicto. También muestrea nueve imágenes del cruce de vídeo con la transición WebM activada. La prueba móvil admite desplazamiento vertical dentro de la zona crema cuando los tres remates juntos no caben a 16 px. En ese caso el voto tiene un botón propio debajo de la tarjeta.

## Límites del contrato y de las pruebas

- La vista de juego entrega recuentos, autoría tras el cierre y voto propio autorizado. No entrega identidades de todos los votantes. El [veredicto](screens/reveal_1920x1080_larga-8j.png) muestra totales, retratos de autores y puntos. Mostrar retratos por votante exigiría una ampliación de permisos y de la proyección del servidor.
- La aparición de A y B sigue las etapas del servidor. La interfaz conserva su orden y sus animaciones de entrada. El intervalo exacto entre etapas depende del motor y no se sustituye por un temporizador visual de 2,5 s.
- La [final móvil con remates](screens/voting_360x740_remates-8j.png) permite leer el texto completo por desplazamiento interno cuando es necesario. El archivo PNG y el contorno exterior conservan sus proporciones.
- Las capturas son de Chromium con tamaños simulados. Queda por comprobar Safari físico, dispositivos físicos y una partida completa en la vista previa con Supabase real.
