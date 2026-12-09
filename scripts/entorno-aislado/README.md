# Entorno aislado de pruebas

Sirve para probar las migraciones y jugar partidas reales en el navegador sin tocar producción.

1. Postgres 16 local (puerto 54322, socket `/tmp`): crea la base `adria`, aplica `bootstrap.sql` (los stubs de `auth`, `extensions` y `realtime`) y después las migraciones, en el orden de `order.txt`.
2. `node gateway.mjs`: una pasarela compatible con la API de Supabase en el puerto 54321. Solo implementa la autenticación anónima y las RPC; no tiene tiempo real.
3. `VITE_SUPABASE_URL=http://localhost:54321 VITE_SUPABASE_PUBLISHABLE_KEY=local npx vite --port 5173`
4. Partidas:
   - `node e2e.mjs <jugadores> <carpeta> --fast [--long] [--tv=WxH] [--phone=WxH] [--after=rematch|switch-quiz|switch-respondelo]`
   - `node modes.mjs quiz|respondelo <carpeta>`

Los scripts usan rutas absolutas del entorno donde se crearon (`/home/claude/...`). Para usarlos en otra máquina, hay que ajustarlas.
