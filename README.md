# Adria Game

Videojuego de fiesta familiar con una pantalla de televisión y mandos móviles.

- `/` abre el plató y crea o recupera la sala del anfitrión mediante Supabase Auth anónimo.
- El QR abre `/play/:code`, donde cada móvil elige nombre y avatar. Ambas pantallas recuperan su identidad al recargar en el mismo navegador.
- El plató recibe avisos por Realtime privado y relee el estado autorizado cada 15 segundos. El servidor controla presencia, aforo y permisos.
- El inicio se habilita con una persona conectada. La TV muestra los avatares por páginas y conserva el total visible. El piloto individual usa una respuesta preescrita de La casa. Requiere la migración coordinada de [aforo libre](docs/CAMBIO_AFORO_LIBRE.md). El motor de rondas queda para una fase posterior.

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
| `src/features/lobby/` | Plató, sincronización de sala, QR, avatares y música. |
| `src/features/player/` | Entrada y espera del participante en el móvil. |
| `src/lib/supabase/` | Cliente, Auth anónimo y operaciones RPC de Supabase. |

## Supabase Realtime

Configura `VITE_SUPABASE_URL` y `VITE_SUPABASE_PUBLISHABLE_KEY` en Vercel o en una copia local de `.env.example` llamada `.env.local`. También se admite `VITE_SUPABASE_ANON_KEY`. Si las dos claves tienen valor, prevalece la publicable. Las variables `VITE_` son públicas en el navegador.

La sala requiere Anonymous Sign-Ins y la migración `supabase/migrations/20261207_adria_multiplayer_foundation.sql` aplicada en el proyecto correspondiente. Coordina cambios de base de datos desde ChatGPT.

## Vercel

`vercel.json` configura la instalación reproducible, la compilación y el directorio de salida. La reescritura permite que React Router resuelva las rutas al abrirlas directamente. Cuando se autorice el despliegue, importa el repositorio como proyecto Vite con Node.js 24. Configura las variables públicas en Vercel cuando se autorice Supabase.
