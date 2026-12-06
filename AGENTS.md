# Instrucciones de trabajo — Adria Game

## Documento de producto obligatorio

Antes de planificar o implementar funcionalidades, leer completo `docs/DOCUMENTO_MAESTRO.md`. Es la especificación maestra original (versión 1.0, 6 de diciembre de 2026): preserva las decisiones acordadas y señala explícitamente las pendientes. No reemplazarla por resúmenes ni asumir que los enlaces de referencias visuales autorizan copiar recursos protegidos.

La sección 14 del documento describe el estado técnico **en la fecha de redacción** y su estructura es orientativa; prevalece el estado real de la rama `main`. El proyecto ya cuenta con React/Vite, cliente opcional de Supabase y despliegue Vercel. No iniciar un proyecto nuevo.

## Procedimiento de desarrollo

1. Auditar el repositorio y explicar archivos afectados, plan y alcance antes de cambios sustanciales.
2. Trabajar por fases, verificando cada una antes de pasar a la siguiente. No dar por implementado lo que sea prototipo, maqueta o datos simulados.
3. Mantener el arranque en `src/main.jsx`, las rutas en `src/app/`, funcionalidades en `src/features/` e integraciones en `src/lib/`; adaptar el documento maestro a la estructura existente sin duplicaciones.
4. Mantener separados el escenario anfitrión/TV y el mando jugador/móvil, con un diseño pastel propio, expresivo y lúdico, no una interfaz genérica de panel administrativo.
5. Conservar `package-lock.json`. Ejecutar `npm ci` y `npm run build` después de cambios y comprobar las rutas y estados afectados.
6. No borrar funciones existentes ni inventar reglas de juego donde el documento señale decisiones pendientes. En particular, el reparto de tres preguntas por persona en duelos de dos autores exige decidir cómo manejar un número impar de jugadores; no asumir una solución.
7. Nunca confiar en el navegador para asignar puntos, validar votos, revelar autores antes de tiempo ni decidir el estado definitivo de la partida. Planificar control de acceso, reglas RLS y verificación del lado del servidor al implementar el multijugador real.
8. Usar solo variables VITE_ **públicas** para Supabase; nunca incluir secretos, contraseñas ni claves service_role en frontend o Git. El cliente admite `VITE_SUPABASE_ANON_KEY` y `VITE_SUPABASE_PUBLISHABLE_KEY` (esta última prevalece), junto a `VITE_SUPABASE_URL`.
9. Supabase es el proyecto `nmlrnofzevmzfizsyaxp`; el esquema público se encontraba vacío al iniciar el desarrollo. Las modificaciones de base de datos se coordinan desde ChatGPT, con migraciones versionadas en GitHub. No aplicar migraciones ni inventar tablas en producción sin acuerdo previo.
10. GitHub y Vercel ya están conectados, pero no activar servicios de pago ni habilitar integraciones adicionales sin autorización. Informar de los archivos creados o modificados, pruebas ejecutadas y tareas pendientes.

## Próxima tarea

Con el documento maestro ahora disponible: realizar una revisión breve de la arquitectura actual frente al documento, identificar reglas no resueltas y proponer la primera fase visual implementable (inicio, acceso a sala y sala de espera). **Solicitar autorización antes de desarrollar esa fase.**

## Corrección de flujo aprobada por el propietario (posterior al documento maestro)

**La experiencia no es un portal de crear/unirse a partidas.** Al abrir la web en la televisión se crea o recupera automáticamente una única sesión de juego para esa pantalla y se muestra **directamente la sala de espera con un QR auténtico**. Los jugadores escanean el QR, ponen nombre, eligen avatar y entran en la sesión que se está proyectando. El proceso de creación de sala/código es interno, invisible y automático; no mostrar opciones «Crear partida» ni «Unirse a una partida» en la interfaz principal. La TV presenta participantes y controles para iniciar el juego cuando se alcance el mínimo definido. La interfaz móvil es el mando; no necesita lobby general ni buscador de salas. Cualquier ruta `/join` o código manual debe considerarse únicamente recuperación opcional, no la entrada principal. Esta decisión del propietario prevalece sobre las secciones anteriores de `docs/DOCUMENTO_MAESTRO.md` que describan un menú de creación/unión manual. Mantener el requisito de distinguir claramente los prototipos visuales de las salas reales: no dibujar un QR falso o una sesión compartida ficticia como si funcionara.
