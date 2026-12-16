import { dashboard } from './dashboard.mjs';

const encoder = new TextEncoder();
const hash = async (s) => new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(s)));
const hex = bytes => Array.from(bytes, b => b.toString(16).padStart(2, '0')).join('');
const headers = { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer' };
function json(data, status = 200) {
  return Response.json(data, { status, headers });
}

async function authorized(request, env) {
  if (typeof env.ADMIN_TOKEN !== 'string' || env.ADMIN_TOKEN.length < 32) return false;
  const supplied = request.headers.get('Authorization') || '';
  if (!supplied.startsWith('Bearer ') || supplied.length > 1024) return false;
  const [a, b] = await Promise.all([hash(supplied.slice(7)), hash(env.ADMIN_TOKEN)]);
  let different = 0;
  for (let i = 0; i < a.length; i++) different |= a[i] ^ b[i];
  return different === 0;
}

async function readBody(request) {
  if (!request.headers.get('Content-Type')?.toLowerCase().startsWith('application/json')) throw new Error('type');
  const reader = request.body?.getReader();
  if (!reader) throw new Error('empty');
  const chunks = [];
  let size = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > 1024) { await reader.cancel(); throw new Error('large'); }
      chunks.push(value);
    }
  } finally { reader.releaseLock(); }
  const bytes = new Uint8Array(size);
  let offset = 0;
  for (const part of chunks) { bytes.set(part, offset); offset += part.length; }
  return JSON.parse(new TextDecoder().decode(bytes));
}

export function validReport(body) {
  return body !== null && typeof body === 'object' && !Array.isArray(body) &&
    Object.keys(body).length === 3 && typeof body.id === 'string' &&
    /^[A-Za-z0-9_-]{32}$/.test(body.id) &&
    ['android', 'windows'].includes(body.platform) &&
    Number.isSafeInteger(body.build) && body.build > 0 && body.build <= 2147483647;
}

export const UPSERT = `INSERT INTO installations (id_hash, platform, build, first_seen, last_seen)
VALUES (?, ?, ?, ?, ?)
ON CONFLICT(id_hash) DO UPDATE SET
  build = excluded.build, last_seen = excluded.last_seen
WHERE installations.platform = excluded.platform
  AND installations.last_seen < excluded.last_seen`;

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    try {
      if (request.method === 'GET' && path === '/') {
        return new Response(dashboard, { headers: {
          ...headers, 'Content-Type': 'text/html; charset=utf-8',
          'Content-Security-Policy': "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'",
        }});
      }
      if (request.method === 'GET' && path === '/health') return json({ok: true});
      if (request.method === 'POST' && path === '/v1/heartbeat') {
        // IP is used transiently for approximate abuse limiting, not stored in D1.
        const ip = request.headers.get('CF-Connecting-IP') || 'unknown';
        const { success } = await env.REPORT_LIMIT.limit({key: 'report:' + ip});
        if (!success) return json({error: 'rate limited'}, 429);
        let data;
        try { data = await readBody(request); } catch { return json({error: 'invalid report'}, 400); }
        if (!validReport(data)) return json({error: 'invalid report'}, 400);
        const idHash = hex(await hash(data.id));
        const day = new Date().toISOString().slice(0, 10);
        await env.DB.prepare(UPSERT).bind(idHash, data.platform, data.build, day, day).run();
        return new Response(null, {status: 204, headers});
      }
      if (request.method === 'GET' && path === '/v1/stats') {
        if (!await authorized(request, env)) return json({error: 'unauthorized'}, 401);
        const now = new Date();
        const since = days => new Date(now.getTime() - (days - 1) * 86400000).toISOString().slice(0,10);
        const result = await env.DB.prepare(`SELECT platform, COUNT(*) AS installations,
          SUM(CASE WHEN last_seen >= ? THEN 1 ELSE 0 END) AS active_today,
          SUM(CASE WHEN last_seen >= ? THEN 1 ELSE 0 END) AS active_7d,
          SUM(CASE WHEN last_seen >= ? THEN 1 ELSE 0 END) AS active_30d
          FROM installations GROUP BY platform`).bind(since(1),since(7),since(30)).all();
        const builds = await env.DB.prepare(`SELECT platform, build, COUNT(*) AS installations
          FROM installations WHERE last_seen >= ? GROUP BY platform, build ORDER BY platform, build DESC`)
          .bind(since(30)).all();
        const platforms = result.results;
        const totals = Object.fromEntries(['installations','active_today','active_7d','active_30d'].map(
          key => [key, platforms.reduce((sum, row) => sum + Number(row[key]), 0)]));
        return json({as_of: now.toISOString(), totals, platforms, builds_30d: builds.results});
      }
      return json({error: 'not found'}, 404);
    } catch {
      return json({error: 'service unavailable'}, 503);
    }
  },
};
