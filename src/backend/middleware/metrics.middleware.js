// metrics.middleware — Prometheus metrics for the API (scraped from GET /metrics).
//   http_requests_total            counter    every request, by method / route / status code
//   http_request_duration_seconds  histogram  latency, used for P50 / P95 / P99 in Grafana
//   http_request_errors_total      counter    requests that ended in 4xx or 5xx, by status class
//   agrisphere_app_info            gauge      always 1, its "version" label is the running release
// plus the default Node.js process metrics (CPU, memory, event loop lag, GC).
const client = require('prom-client');
const APP_VERSION = require('../config/version');

const register = new client.Registry();
register.setDefaultLabels({ service: 'agrisphere-api' });
client.collectDefaultMetrics({ register });

const httpRequestsTotal = new client.Counter({
  name: 'http_requests_total',
  help: 'Total HTTP requests handled by the API',
  labelNames: ['method', 'route', 'status_code'],
  registers: [register]
});

const httpRequestDuration = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request latency in seconds',
  labelNames: ['method', 'route', 'status_code'],
  buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10],
  registers: [register]
});

const httpErrorsTotal = new client.Counter({
  name: 'http_request_errors_total',
  help: 'HTTP requests that ended with a 4xx or 5xx status',
  labelNames: ['method', 'route', 'status_class'],
  registers: [register]
});

const appInfo = new client.Gauge({
  name: 'agrisphere_app_info',
  help: 'Running release of the API (the value is always 1)',
  labelNames: ['version'],
  registers: [register]
});
appInfo.set({ version: APP_VERSION }, 1);

// Route template instead of the raw URL (/machinery/:id, not /machinery/66f0...), so the
// number of time series stays small. Unknown paths share one "unmatched" label.
function routeLabel(req) {
  if (req.route && req.route.path) return (req.baseUrl || '') + String(req.route.path);
  if (req.baseUrl) return req.baseUrl + '/*'; // static folders such as /uploads
  return 'unmatched';
}

function metricsMiddleware(req, res, next) {
  if (req.path === '/metrics') return next(); // Prometheus scrapes are not app traffic
  const stop = httpRequestDuration.startTimer();
  res.on('finish', () => {
    const labels = { method: req.method, route: routeLabel(req), status_code: String(res.statusCode) };
    stop(labels);
    httpRequestsTotal.inc(labels);
    if (res.statusCode >= 400) {
      httpErrorsTotal.inc({ method: req.method, route: labels.route, status_class: res.statusCode >= 500 ? '5xx' : '4xx' });
    }
  });
  next();
}

async function metricsHandler(req, res) {
  res.set('Content-Type', register.contentType);
  res.set('Cache-Control', 'no-store');
  res.end(await register.metrics());
}

module.exports = { metricsMiddleware, metricsHandler, register };
