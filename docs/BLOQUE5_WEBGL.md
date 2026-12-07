# Adria Game — Bloque 5: primera capa WebGL

## Estado actual
- El plató mantiene tres gradas curvas con hasta 25 concursantes visibles a la vez.
- `StageArena.jsx` conserva la estructura HTML accesible (nombres, estados, puestos).
- `ArenaWebGL.jsx` crea **un único contexto WebGL** compartido por los personajes, en vez de abrir 25 canvas.
- Los personajes son mallas volumétricas reales con geometría de triángulos, luces, expresiones, peinados, colores, cuerpos y accesorios. No son todavía modelos 3D artesanales de calidad final, ni tienen esqueleto/rig cinematográfico.
- Bruno y Vera son dos anfitriones 3D exclusivos fuera de los 25 personajes elegibles.
- Se respeta `prefers-reduced-motion` y la opción de animación desactivada del anfitrión.
- Si no hay WebGL o se pierde el contexto, siguen visibles los retratos SVG anteriores.
- La capa WebGL no se usa en los móviles de votación: estos siguen utilizando las vistas ligeras de siempre.

## Límites deliberados de la primera versión
- La cámara usa proyección televisiva ortográfica con profundidad simplificada; todavía no hay un escenario 3D de producción con iluminación avanzada.
- Las mallas son low-poly generadas por código, no modelos artísticos definitivos con huesos.
- Los modelos siguen la posición de las gradas HTML. La composición en televisores grandes y móviles debe validarse visualmente en una vista previa antes de pasar a producción.
- No se añaden librerías ni texturas externas para mantener el peso inicial y evitar dependencias WebGL no verificadas.

## Siguiente fase
1. Probar visualmente en TV y navegador con WebGL.
2. Ajustar perspectiva, sombras y escalas reales a partir de capturas.
3. Diseñar modelos riggeados de los 25 personajes con siluetas realmente distintas y animaciones faciales/corporales.
4. Incorporar el plató tridimensional, cámaras con travelling, presentadores con gestos y efectos de concurso.
5. Medir FPS con 8, 17 y 25 participantes, y activar un perfil ligero en dispositivos limitados.

No se publica a producción por estos cambios: la rama del Bloque 5 sigue siendo `feat/bloque4-chatgpt`.
