# Adria Game

Base técnica de un videojuego web con React, Vite, React Router y Lucide React. La ruta inicial muestra un marcador provisional mientras se define el juego en el documento maestro.

## Desarrollo local

Requiere Node.js 24 y npm.

```sh
npm ci
npm run dev
npm run build
npm run preview
```

Vite genera la compilación en `dist/`. Ejecuta `npm run preview` después de compilar para servirla localmente.

## Estructura

| Ruta | Responsabilidad |
| --- | --- |
| `src/main.jsx` | Arranque de React. |
| `src/app/` | Rutas y composición global de la aplicación. |
| `src/features/game/` | Módulo del videojuego. |
| `src/lib/supabase/` | Acceso al futuro cliente de Supabase. |

## Supabase Realtime

El proyecto arranca y compila sin variables de Supabase. Para habilitar el cliente, configura `VITE_SUPABASE_URL` y `VITE_SUPABASE_ANON_KEY` en Vercel o en una copia local de `.env.example` llamada `.env.local`. También se admite `VITE_SUPABASE_PUBLISHABLE_KEY`, que tiene prioridad si ambas claves tienen valor. Las variables con prefijo `VITE_` son públicas en el navegador. Usa únicamente una clave pública `anon` o publicable.

`getSupabaseClient()` devuelve `null` si la integración está deshabilitada. Con la URL y una clave configuradas, crea el cliente de forma diferida al invocarse. Las futuras funcionalidades podrán abrir canales con `client.channel(...)` y deberán retirarlos con `client.removeChannel(channel)` cuando dejen de usarlos.

## Vercel

`vercel.json` configura la instalación reproducible, la compilación y el directorio de salida. La reescritura permite que React Router resuelva las rutas al abrirlas directamente. Cuando se autorice el despliegue, importa el repositorio como proyecto Vite con Node.js 24. Configura las variables públicas en Vercel cuando se autorice Supabase.
