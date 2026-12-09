// Minimal Supabase-compatible gateway for local isolated testing:
// - /auth/v1: anonymous sign-up, refresh, user (HS256 JWT)
// - /rest/v1/rpc/:fn: calls public functions as role authenticated/anon with JWT claims
// Realtime is not provided (the app falls back to periodic refresh).
import http from 'node:http';
import crypto from 'node:crypto';
import pg from 'pg';

const SECRET = 'local-test-secret-local-test-secret';
const pool = new pg.Pool({ host: '/tmp', port: 54322, user: 'postgres', database: process.env.PGDATABASE || 'adria', max: 20 });
const b64 = (v) => Buffer.from(v).toString('base64url');
function sign(claims) {
  const head = b64(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = b64(JSON.stringify(claims));
  const sig = crypto.createHmac('sha256', SECRET).update(head + '.' + body).digest('base64url');
  return `${head}.${body}.${sig}`;
}
function verify(token) {
  const [h, b, s] = (token || '').split('.');
  if (!s) return null;
  const expected = crypto.createHmac('sha256', SECRET).update(h + '.' + b).digest('base64url');
  if (expected !== s) return null;
  const claims = JSON.parse(Buffer.from(b, 'base64url').toString());
  if (claims.exp && claims.exp < Date.now() / 1000) return null;
  return claims;
}
const refreshTokens = new Map();
async function session(userId) {
  const now = Math.floor(Date.now() / 1000);
  const claims = { sub: userId, role: 'authenticated', aud: 'authenticated', is_anonymous: true, iat: now, exp: now + 3600 };
  const refresh = crypto.randomUUID();
  refreshTokens.set(refresh, userId);
  const user = { id: userId, aud: 'authenticated', role: 'authenticated', is_anonymous: true, email: '', phone: '',
    app_metadata: { provider: 'anonymous', providers: [] }, user_metadata: {}, identities: [],
    created_at: new Date().toISOString(), updated_at: new Date().toISOString() };
  return { access_token: sign(claims), token_type: 'bearer', expires_in: 3600, expires_at: now + 3600, refresh_token: refresh, user };
}

const fnCache = new Map();
async function signature(name) {
  if (fnCache.has(name)) return fnCache.get(name);
  const { rows } = await pool.query(`select p.proargnames names, array(select format_type(t,null) from unnest(p.proargtypes) t) types
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname=$1`, [name]);
  fnCache.set(name, rows);
  return rows;
}

function send(res, status, body, extra = {}) {
  res.writeHead(status, { 'content-type': 'application/json', 'access-control-allow-origin': '*',
    'access-control-allow-headers': '*', 'access-control-allow-methods': 'GET,POST,PATCH,DELETE,OPTIONS', ...extra });
  res.end(body === undefined ? '' : JSON.stringify(body));
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') return send(res, 204);
  let raw = '';
  for await (const chunk of req) raw += chunk;
  const body = raw ? JSON.parse(raw) : {};
  const url = new URL(req.url, 'http://x');
  try {
    if (url.pathname === '/auth/v1/signup') {
      const id = crypto.randomUUID();
      await pool.query('insert into auth.users(id) values($1)', [id]);
      return send(res, 200, await session(id));
    }
    if (url.pathname === '/auth/v1/token' && url.searchParams.get('grant_type') === 'refresh_token') {
      const id = refreshTokens.get(body.refresh_token);
      if (!id) return send(res, 400, { error: 'invalid_grant', error_description: 'Invalid Refresh Token' });
      return send(res, 200, await session(id));
    }
    if (url.pathname === '/auth/v1/user') {
      const claims = verify((req.headers.authorization || '').replace(/^Bearer /i, ''));
      if (!claims) return send(res, 401, { msg: 'invalid JWT' });
      return send(res, 200, (await session(claims.sub)).user);
    }
    if (url.pathname === '/auth/v1/logout') return send(res, 204);
    const m = url.pathname.match(/^\/rest\/v1\/rpc\/([a-z0-9_]+)$/);
    if (m) {
      const claims = verify((req.headers.authorization || '').replace(/^Bearer /i, ''));
      const role = claims?.role === 'authenticated' ? 'authenticated' : 'anon';
      const sigs = await signature(m[1]);
      const keys = Object.keys(body);
      const sig = sigs.find(s => keys.every(k => (s.names || []).includes(k)) && (s.names || []).length >= keys.length) || sigs[0];
      if (!sig) return send(res, 404, { code: 'PGRST202', message: 'Could not find the function public.' + m[1] });
      const args = keys.map((k, i) => `${k} => $${i + 1}::${sig.types[sig.names.indexOf(k)]}`);
      const values = keys.map(k => { const t = sig.types[sig.names.indexOf(k)]; const v = body[k];
        if (t === 'jsonb' || t === 'json') return v === undefined ? null : JSON.stringify(v);
        return (v !== null && typeof v === 'object') ? JSON.stringify(v) : v; });
      const client = await pool.connect();
      try {
        await client.query('begin');
        await client.query(`select set_config('request.jwt.claims', $1, true), set_config('role', $2, true)`,
          [JSON.stringify(claims || { role: 'anon' }), role]);
        await client.query(`set local role ${role}`);
        const { rows } = await client.query(`select to_jsonb(public.${m[1]}(${args.join(',')})) as r`, values);
        await client.query('commit');
        return send(res, 200, rows[0].r);
      } catch (error) {
        await client.query('rollback').catch(() => {});
        return send(res, 400, { code: error.code, message: error.message, details: error.detail ?? null, hint: error.hint ?? null });
      } finally { client.release(); }
    }
    return send(res, 404, { message: 'not found' });
  } catch (error) {
    return send(res, 500, { message: error.message });
  }
});
server.on('upgrade', (req, socket) => socket.destroy());
server.listen(Number(process.env.PORT || 54321), () => console.log('gateway on', server.address().port));
