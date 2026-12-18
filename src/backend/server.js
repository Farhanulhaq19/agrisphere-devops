require('dotenv').config();
const http = require('http');
const path = require('path');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const mongoose = require('mongoose');
const { sanitize } = require('./middleware/sanitize.middleware');

// refuse to start with a missing / weak secret: anyone could forge logins otherwise
if (!process.env.JWT_SECRET || process.env.JWT_SECRET.length < 16 || /change-me/i.test(process.env.JWT_SECRET)) {
  console.error('JWT_SECRET in backend/.env is missing or too weak. Set it to a long random text (at least 16 characters).');
  process.exit(1);
}
if (!process.env.MONGO_URI) {
  console.error('MONGO_URI is missing in backend/.env');
  process.exit(1);
}

const { metricsMiddleware } = require('./middleware/metrics.middleware');
const ops = require('./routes/ops.routes');

const app = express();
app.set('trust proxy', 1); // correct client IPs behind Render / other hosting proxies (rate limits)
app.use(metricsMiddleware); // first, so every request is counted and timed
app.use(ops.router); // /health, /ready, /api/version, /metrics
// security headers; images must stay loadable from the web app on another origin
// The server runs on plain http on the local network, so don't tell browsers to switch links to https
// (that breaks the APK download page with ERR_SSL_PROTOCOL_ERROR). On real hosting (Render) https is used anyway.
app.use(helmet({
  crossOriginResourcePolicy: { policy: 'cross-origin' },
  contentSecurityPolicy: { directives: { upgradeInsecureRequests: null } },
  strictTransportSecurity: false
}));
app.use(cors({ origin: process.env.CORS_ORIGIN || '*' }));
app.use(express.json({ limit: '8mb' })); // photos / payment screenshots are sent as base64
app.use(sanitize); // blocks NoSQL-injection style input on every route

// payment screenshots are private (served through /api/agri/receipt with a login check)
app.use('/uploads/payments', (req, res) => res.status(403).json({ message: 'Private file' }));
app.use('/uploads', express.static(path.join(__dirname, 'uploads'), { maxAge: '7d' }));
// stock photos of crops / machines (the same photos the app has built in)
app.use('/stock', express.static(require('./utils/crops').PHOTO_DIR, { maxAge: '30d' }));
app.use('/api/agri', require('./routes'));

app.get('/', (req, res) => res.send('AgriSphere API is running'));
// quick check used by the app, the hosting platform and the demo: is the API up and is MongoDB connected?
app.get('/api/health', async (req, res) => res.json({
  ok: true,
  version: ops.APP_VERSION,
  db: ['disconnected', 'connected', 'connecting', 'disconnecting'][mongoose.connection.readyState] || 'unknown',
  ai: await require('./routes/ai/ai.routes').provider(), // ollama | groq | anthropic | offline
  push: !!(process.env.FIREBASE_SERVICE_ACCOUNT || process.env.FIREBASE_SERVICE_ACCOUNT_JSON),
  time: new Date()
}));
app.use('/api/auth', require('./routes/auth/auth.routes'));

// ---- APK download page: open http://<this-computer-ip>:5000/download on a phone (same Wi-Fi)
const fs = require('fs');
function latestApk() {
  const dir = path.join(__dirname, '..', 'build', 'app', 'outputs', 'flutter-apk');
  try {
    return fs.readdirSync(dir)
      .filter(f => /^app-(release|profile|debug)\.apk$/.test(f))
      .map(f => ({ f: path.join(dir, f), t: fs.statSync(path.join(dir, f)).mtimeMs, size: fs.statSync(path.join(dir, f)).size }))
      .sort((a, b) => b.t - a.t)[0] || null;
  } catch (e) {
    return null;
  }
}
app.get('/download', (req, res) => {
  const apk = latestApk();
  const built = apk ? new Date(apk.t).toLocaleString('en-PK') : '';
  res.send(`<!doctype html><html lang="ur"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>AgriSphere</title><style>
body{margin:0;font-family:system-ui,sans-serif;background:#16803C;color:#fff;text-align:center;padding:28px 18px}
h1{font-size:34px;margin:10px 0}p{font-size:18px;line-height:1.6}
a.btn{display:block;background:#fff;color:#0F5F2C;font-size:24px;font-weight:800;padding:22px;border-radius:20px;text-decoration:none;margin:26px 0}
.box{background:rgba(255,255,255,.14);border-radius:18px;padding:14px;text-align:right;direction:rtl;font-size:17px;line-height:1.9}
small{opacity:.8}</style></head><body>
<div style="font-size:70px">🌾</div><h1>AgriSphere</h1>
${apk ? `<a class="btn" href="/download/agrisphere.apk">⬇️ ڈاؤن لوڈ کریں<br><small style="font-size:15px">Download app (${(apk.size / 1048576).toFixed(0)} MB)</small></a>
<div class="box">1. اوپر والا بٹن دبائیں<br>2. فائل کھولیں اور "انسٹال" دبائیں<br>3. اگر پوچھے تو "اس ذریعے سے اجازت دیں" آن کریں</div>
<p><small>Built ${built}</small></p>` : '<p>No app file yet. Build it first on the computer.</p>'}
</body></html>`);
});
app.get('/download/agrisphere.apk', (req, res) => {
  const apk = latestApk();
  if (!apk) return res.status(404).json({ message: 'No APK built yet' });
  res.type('application/vnd.android.package-archive');
  res.download(apk.f, 'AgriSphere.apk');
});

// any error that escaped a route: answer in JSON (the app shows the message) instead of an HTML page
app.use((err, req, res, next) => {
  if (err.type === 'entity.too.large') return res.status(413).json({ message: 'File is too large. Please use a smaller photo.' });
  if (err.type === 'entity.parse.failed') return res.status(400).json({ message: 'Invalid request data' });
  console.error('Unhandled error:', err.message);
  res.status(500).json({ message: 'Something went wrong. Please try again.' });
});
app.use((req, res) => res.status(404).json({ message: 'Not found' }));

process.on('unhandledRejection', (e) => console.error('Unhandled promise rejection:', e && e.message));

const PORT = process.env.PORT || 5000;
const server = http.createServer(app);
const io = require('./services/realtime.service').initRealtime(server); // live chat + notifications
// Listen at once, so /health (liveness) answers while MongoDB is still starting; /ready stays
// 503 until the database is connected, so Kubernetes sends no user traffic before that.
server.listen(PORT, '0.0.0.0', () => console.log(`API running on port ${PORT} (${ops.APP_VERSION})`));
// data layer: background jobs start once MongoDB is connected
require('./config/database').connectDatabase(() => {
  // live events raised on another API pod reach the apps connected to this one
  require('./services/realtime.service').startRelay();
  // release cart stock, machinery slots and warehouse space whose 30-minute hold ran out
  require('./services/holds.service').startHoldSweeper();
  require('./services/priceAlerts.service').startPriceAlerts();
});

// Graceful stop (Kubernetes sends SIGTERM during a rolling update): stop taking new requests,
// let the running ones finish, close live connections and the database, then exit.
let stopping = false;
function shutdown(signal) {
  if (stopping) return;
  stopping = true;
  console.log(`${signal} received: finishing open requests before exit`);
  ops.markStopping();
  require('./services/realtime.service').stopRelay();
  setTimeout(() => process.exit(0), 25000).unref(); // hard stop if something hangs
  server.close(() => {
    mongoose.connection.close(false).finally(() => process.exit(0));
  });
  io.disconnectSockets(true); // live clients reconnect to another pod
}
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));

module.exports = { app };
