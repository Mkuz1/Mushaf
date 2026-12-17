// The sync mailbox: one encrypted blob per sync code, stored in D1 (binding SYNC).
//
//   GET    /api/sync/<id>   → 200 the blob, ETag "<version>"; 404 when there is none yet
//   PUT    /api/sync/<id>   → If-Match "<version>" replaces it, If-None-Match * creates it;
//                             412 with the current ETag when another device wrote first
//   DELETE /api/sync/<id>   → erases it
//
// The id is derived from the sync code on the device and the blob is encrypted there with a key that never
// leaves the devices, so the server cannot read anything it stores.

const MAX_BYTES = 1024 * 1024;
const ID = /^[0-9a-f]{64}$/;
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, If-Match, If-None-Match',
  'Access-Control-Expose-Headers': 'ETag',
  'Access-Control-Max-Age': '86400',
};

const reply = (status, body = null, headers = {}) =>
  new Response(body, {
    status,
    headers: { ...CORS, 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...headers },
  });
const tag = (v) => `"${v}"`;
const version = (h) => {
  const m = /^"?(\d+)"?$/.exec((h || '').trim());
  return m ? Number(m[1]) : null;
};

// The table, created on first use by each server instance (the same statement as schema.sql).
const SCHEMA =
  'CREATE TABLE IF NOT EXISTS boxes (id TEXT PRIMARY KEY, version INTEGER NOT NULL, data BLOB NOT NULL, updated INTEGER NOT NULL)';
let ready = null;

export async function onRequest({ request, env, params }) {
  if (request.method === 'OPTIONS') return reply(204);
  const id = String(params.id || '');
  if (!ID.test(id)) return reply(400, 'bad id');
  const db = env.SYNC;
  if (!db) return reply(503, 'sync is not set up on this server');
  ready ||= db.exec(SCHEMA).catch((e) => {
    ready = null;
    throw e;
  });
  await ready;

  if (request.method === 'GET') {
    const row = await db.prepare('SELECT version, data FROM boxes WHERE id = ?').bind(id).first();
    if (!row) return reply(404);
    return reply(200, new Uint8Array(row.data), { 'Content-Type': 'application/octet-stream', ETag: tag(row.version) });
  }

  if (request.method === 'DELETE') {
    await db.prepare('DELETE FROM boxes WHERE id = ?').bind(id).run();
    return reply(204);
  }

  if (request.method !== 'PUT') return reply(405, null, { Allow: 'GET, PUT, DELETE, OPTIONS' });

  const declared = Number(request.headers.get('Content-Length') || 0);
  if (declared > MAX_BYTES) return reply(413);
  const body = new Uint8Array(await request.arrayBuffer());
  if (body.length === 0) return reply(400, 'empty');
  if (body.length > MAX_BYTES) return reply(413);
  const now = Date.now();

  const current = async () => {
    const row = await db.prepare('SELECT version FROM boxes WHERE id = ?').bind(id).first();
    return reply(412, null, row ? { ETag: tag(row.version) } : {});
  };

  if ((request.headers.get('If-None-Match') || '').trim() === '*') {
    const r = await db
      .prepare('INSERT INTO boxes (id, version, data, updated) VALUES (?, 1, ?, ?) ON CONFLICT(id) DO NOTHING')
      .bind(id, body, now)
      .run();
    return r.meta.changes === 1 ? reply(201, null, { ETag: tag(1) }) : current();
  }

  const expected = version(request.headers.get('If-Match'));
  if (expected === null) return reply(428, 'If-Match or If-None-Match is required');
  const r = await db
    .prepare('UPDATE boxes SET data = ?, version = version + 1, updated = ? WHERE id = ? AND version = ?')
    .bind(body, now, id, expected)
    .run();
  return r.meta.changes === 1 ? reply(200, null, { ETag: tag(expected + 1) }) : current();
}
