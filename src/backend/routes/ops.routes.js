// ops.routes — endpoints for Kubernetes probes, Prometheus and the live version check.
//   GET /health       liveness: the process is up (never touches the database)
//   GET /ready        readiness: 200 only while MongoDB is connected and the pod is not stopping
//   GET /api/version  the release string shown in the web app footer
//   GET /metrics      Prometheus metrics (see middleware/metrics.middleware.js)
const os = require('os');
const express = require('express');
const mongoose = require('mongoose');
const APP_VERSION = require('../config/version');
const { metricsHandler } = require('../middleware/metrics.middleware');

const router = express.Router();
const startedAt = new Date().toISOString();
const DB_STATES = ['disconnected', 'connected', 'connecting', 'disconnecting'];
let stopping = false;

const noStore = (res) => res.set('Cache-Control', 'no-store');
const dbState = () => DB_STATES[mongoose.connection.readyState] || 'unknown';

router.get('/health', (req, res) => {
  noStore(res);
  res.json({ status: 'ok', version: APP_VERSION, pod: os.hostname(), uptimeSeconds: Math.round(process.uptime()), startedAt });
});

router.get('/ready', (req, res) => {
  noStore(res);
  const ready = !stopping && mongoose.connection.readyState === 1;
  res.status(ready ? 200 : 503).json({ ready, db: dbState(), stopping });
});

router.get('/api/version', (req, res) => {
  noStore(res);
  res.json({ version: APP_VERSION, pod: os.hostname() });
});

router.get('/metrics', metricsHandler);

// Returns HTTP 500 on purpose so the 5xx panel and the alert rule can be shown in the demo.
// Off unless ALLOW_TEST_ERRORS=true.
router.get('/api/test-error', (req, res) => {
  if (process.env.ALLOW_TEST_ERRORS !== 'true') return res.status(404).json({ message: 'Not found' });
  res.status(500).json({ message: 'Test error (ALLOW_TEST_ERRORS is on)' });
});

// Called on SIGTERM: readiness turns 503 so Kubernetes stops sending new requests here.
function markStopping() {
  stopping = true;
}

module.exports = { router, markStopping, APP_VERSION };
