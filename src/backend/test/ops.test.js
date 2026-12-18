// Tests for the DevOps endpoints: release string, Kubernetes probes, Prometheus metrics
// and the booking lock. Run with:  npm test   (no database needed)
const test = require('node:test');
const assert = require('node:assert/strict');
const express = require('express');

const APP_VERSION = require('../config/version');
const { metricsMiddleware } = require('../middleware/metrics.middleware');
const ops = require('../routes/ops.routes');
const { withLock } = require('../utils/lock');

function startApp() {
  const app = express();
  app.use(metricsMiddleware);
  app.use(ops.router);
  app.get('/api/agri/items/:id', (req, res) => res.json({ id: req.params.id }));
  app.get('/boom', (req, res) => res.status(500).json({ message: 'boom' }));
  app.use((req, res) => res.status(404).json({ message: 'Not found' }));
  return new Promise((resolve) => {
    const server = app.listen(0, '127.0.0.1', () => resolve({ server, base: `http://127.0.0.1:${server.address().port}` }));
  });
}

const lineWith = (text, ...parts) => text.split('\n').find((l) => !l.startsWith('#') && parts.every((p) => l.includes(p)));

test('release string has the "App Version: vX.Y.Z" form', () => {
  assert.match(APP_VERSION, /^App Version: v\d+\.\d+\.\d+/);
});

test('GET /health answers 200 with the release string and needs no database', async (t) => {
  const { server, base } = await startApp();
  t.after(() => server.close());
  const r = await fetch(base + '/health');
  assert.equal(r.status, 200);
  assert.equal(r.headers.get('cache-control'), 'no-store');
  const body = await r.json();
  assert.equal(body.status, 'ok');
  assert.equal(body.version, APP_VERSION);
});

test('GET /ready is 503 while MongoDB is not connected', async (t) => {
  const { server, base } = await startApp();
  t.after(() => server.close());
  const r = await fetch(base + '/ready');
  assert.equal(r.status, 503);
  assert.equal((await r.json()).ready, false);
});

test('GET /api/version returns the same release string as /health', async (t) => {
  const { server, base } = await startApp();
  t.after(() => server.close());
  const v = await (await fetch(base + '/api/version')).json();
  assert.equal(v.version, APP_VERSION);
});

test('GET /metrics has request totals, latency histogram, error counts and the release', async (t) => {
  const { server, base } = await startApp();
  t.after(() => server.close());
  await fetch(base + '/api/agri/items/42');
  await fetch(base + '/boom');
  await fetch(base + '/no-such-page');
  const r = await fetch(base + '/metrics');
  assert.equal(r.status, 200);
  assert.match(r.headers.get('content-type'), /text\/plain/);
  const text = await r.text();
  assert.ok(lineWith(text, 'http_requests_total{', 'route="/api/agri/items/:id"', 'status_code="200"'), 'route template used as label');
  assert.ok(lineWith(text, 'http_requests_total{', 'route="unmatched"', 'status_code="404"'), 'unknown paths share one label');
  assert.ok(lineWith(text, 'http_request_duration_seconds_bucket{', 'le="0.005"'), 'latency histogram buckets');
  assert.ok(lineWith(text, 'http_request_errors_total{', 'status_class="5xx"', 'route="/boom"'), '5xx error counter');
  assert.ok(lineWith(text, 'agrisphere_app_info{', `version="${APP_VERSION}"`), 'release shown as a label');
  assert.ok(lineWith(text, 'process_cpu_seconds_total'), 'default process metrics');
  assert.equal(lineWith(text, 'route="/metrics"'), undefined, 'scrapes are not counted as traffic');
});

test('GET /api/test-error stays off unless ALLOW_TEST_ERRORS=true', async (t) => {
  const { server, base } = await startApp();
  t.after(() => { server.close(); delete process.env.ALLOW_TEST_ERRORS; });
  assert.equal((await fetch(base + '/api/test-error')).status, 404);
  process.env.ALLOW_TEST_ERRORS = 'true';
  assert.equal((await fetch(base + '/api/test-error')).status, 500);
});

test('withLock(): calls for the same key run one at a time, in order', async () => {
  const order = [];
  let running = 0;
  let most = 0;
  await Promise.all([1, 2, 3, 4, 5].map((i) => withLock('machine:test', async () => {
    running++;
    most = Math.max(most, running);
    await new Promise((r) => setTimeout(r, 5));
    order.push(i);
    running--;
  })));
  assert.equal(most, 1);
  assert.deepEqual(order, [1, 2, 3, 4, 5]);
});
