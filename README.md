# Adria Game

Videojuego de fiesta con una pantalla de televisión y mandos móviles. Esta fase presenta una demostración visual de la sala de espera y de la entrada de jugadores.

- `/` abre el plató y conserva el código y el aforo de la demo al recargar el navegador.
- El QR abre `/play/:code`, donde cada móvil puede probar la entrada con nombre y avatar de forma local.
- Los ajustes del anfitrión permiten ensayar con 0, 7, 8 o 16 participantes. El botón de inicio confirma el ensayo visual a partir de 8.
- Las pantallas identifican la demo y sus estados locales. No hay sincronización entre dispositivos en esta fase.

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
| `src/features/lobby/` | Plató, sesión local, QR, avatares y música de demostración. |
| `src/features/player/` | Entrada y espera del participante en el móvil. |
| `src/lib/supabase/` | Acceso al futuro cliente de Supabase. |

## Supabase Realtime

El proyecto arranca y compila sin variables de Supabase. Para habilitar el cliente, configura `VITE_SUPABASE_URL` y `VITE_SUPABASE_ANON_KEY` en Vercel o en una copia local de `.env.example` llamada `.env.local`. También se admite `VITE_SUPABASE_PUBLISHABLE_KEY`, que tiene prioridad si ambas claves tienen valor. Las variables con prefijo `VITE_` son públicas en el navegador. Usa únicamente una clave pública `anon` o publicable.

`getSupabaseClient()` devuelve `null` si la integración está deshabilitada. Con la URL y una clave configuradas, crea el cliente de forma diferida al invocarse. Las futuras funcionalidades podrán abrir canales con `client.channel(...)` y deberán retirarlos con `client.removeChannel(channel)` cuando dejen de usarlos.

## Vercel

`vercel.json` configura la instalación reproducible, la compilación y el directorio de salida. La reescritura permite que React Router resuelva las rutas al abrirlas directamente. Cuando se autorice el despliegue, importa el repositorio como proyecto Vite con Node.js 24. Configura las variables públicas en Vercel cuando se autorice Supabase.
