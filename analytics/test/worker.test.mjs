import test from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { readFileSync } from 'node:fs';
import worker, { validReport } from '../src/index.mjs';

const token = 'test-admin-token-that-is-at-least-32-characters';
function setup() {
  const db = new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('../migrations/0001_installations.sql', import.meta.url), 'utf8'));
  const env = { ADMIN_TOKEN: token, REPORT_LIMIT: {limit: async () => ({success:true})},
    DB: { prepare: sql => ({ bind: (...args) => ({
      run: async () => db.prepare(sql).run(...args),
      all: async () => ({results: db.prepare(sql).all(...args)}),
    }) }) } };
  return { db, env };
}
const id = 'a'.repeat(32);
const heartbeat = body => new Request('https://example.com/v1/heartbeat', {
  method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)
});
const stats = (auth = token) => new Request('https://example.com/v1/stats', {
  headers:{Authorization:'Bearer '+auth}
});
test('duplicate heartbeat is idempotent; dashboard reports distinct installs', async () => {
  const {db,env}=setup();
  for (const build of [1,2]) assert.equal((await worker.fetch(heartbeat({id,platform:'android',build}),env)).status,204);
  assert.equal((await worker.fetch(heartbeat({id:'b'.repeat(32),platform:'windows',build:2}),env)).status,204);
  assert.equal((await worker.fetch(stats('wrong'),env)).status,401);
  const result=await worker.fetch(stats(),env);
  assert.equal(result.status,200);
  const data=await result.json();
  assert.equal(data.totals.installations,2);
  assert.equal(data.totals.active_today,2);
  assert.equal(data.platforms.length,2);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM installations WHERE id_hash = ?').get(id).n,0);
  db.close();
});
test('invalid payloads and rate-limited requests never write', async () => {
  const {db,env}=setup();
  assert.equal(validReport({id,platform:'android',build:1,clipboard:'private'}),false);
  assert.equal((await worker.fetch(heartbeat({id,platform:'ios',build:1}),env)).status,400);
  assert.equal((await worker.fetch(heartbeat({id,platform:'android',build:1,extra:'x'.repeat(2000)}),env)).status,400);
  env.REPORT_LIMIT.limit=async()=>({success:false});
  assert.equal((await worker.fetch(heartbeat({id,platform:'android',build:1}),env)).status,429);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM installations').get().n,0);
  db.close();
});
