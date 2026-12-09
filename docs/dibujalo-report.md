# Dibújalo · avance de integración

La rama existente `feat/dibujalo` partía de `11423c6`, con las reglas de asignación, tiempos y valores de puntuación en `rules.js`. Los dos ZIP disponibles eran idénticos y contenían únicamente los 38 PNG originales. Se importaron con los nombres y carpetas intactos.

## Implementado

- Catálogo inicial de 200 frases dibujables y 30 comodines en el seed JSON y una migración idempotente.
- Almacenamiento privado para partidas, cadenas, participantes, títulos, votos y borradores. La creación recibe la longitud, el número de cadenas y los tiempos desde configuración de servidor. Los primeros turnos avanzan con plazo de servidor o cuando todas las personas asignadas confirman.
- Lienzo táctil vectorial con lápiz, goma, colores, grosores, deshacer, rehacer, limpieza y reproducción de trazos. El mando conserva el borrador local y puede restaurar una versión más reciente del servidor. El guardado del servidor está implementado como función privada con control de versión y límites de datos.
- Componentes de TV para escritura y dibujo con progreso agregado y hasta ocho retratos. Componentes móviles para frase, dibujo y descripción.

## Verificación

La suite completa pasó con 64 pruebas aprobadas y una omitida. El motor local de Postgres se probó con 4, 6 y 8 participantes. Se comprobaron asignaciones únicas, la revisión de borradores, la repetición de un avance y el rechazo de lectura directa por `authenticated`. Los componentes todavía se prueban mediante un entorno visual, con callbacks simulados para el envío.

Playwright verificó entrada táctil, deshacer, rehacer, recarga y recuperación local en móvil a 360×740 y 390×844, y ocho jugadores en TV a 1280×720 y 1920×1080. [Capturas](screens/dibujalo/)

## Pendientes

Falta recibir la especificación técnica completa mencionada en el encargo. Hace falta para cerrar el contrato de títulos falsos, votación, revelación y puntuación, incluidas las combinaciones de bonificaciones. Quedan pendientes las RPC públicas de Dibújalo, los cambios de modo, el campeonato y las partidas completas en el servicio remoto. El lienzo todavía no está conectado al backend público. Las migraciones preparadas se ejecutaron solo localmente. La rama tiene desactivado el despliegue automático y queda pendiente una Preview funcional del modo tras integrar esos bloques.
