# Screenshots

Taken on 2026-12-18 on the local minikube cluster (profile `agrisphere`) while it ran the images built
from this repository, with a headless browser from the NodePort addresses: `localhost:30080` (app),
`localhost:30300` (Grafana) and `localhost:30900` (Prometheus).

| File | What it shows |
|---|---|
| [`grafana-dashboard.png`](grafana-dashboard.png) | Dashboard **AgriSphere - Service Overview**, last hour: running version, requests per second, 5xx error rate with the 5 % threshold line, P50 / P95 / P99 latency, request rate by route, errors per second, CPU and memory per pod, node CPU and memory, Deployment replicas, the alert panel and the live Loki log panel. The vertical markers are rolling updates; the red bump in the 5xx panel is test traffic sent to `/api/test-error`. |
| [`grafana-alert-rules.png`](grafana-alert-rules.png) | Grafana alerting: the provisioned rule **AgriSphere API 5xx error rate above 5% for 2 minutes**, next to the five rules that Prometheus evaluates. |
| [`prometheus-targets.png`](prometheus-targets.png) | Prometheus **Status > Target health**: cAdvisor, kube-state-metrics, kubelet, node-exporter and the pods (both API replicas, Promtail, Loki, cloudflared) are all `UP`. |
| [`prometheus-alerts.png`](prometheus-alerts.png) | Prometheus **Alerts**: the rule groups `agrisphere-api` and `agrisphere-pods` and their state. |
| [`app-footer-v1.0.0.png`](app-footer-v1.0.0.png) | The web app served through the cluster, with the version footer `App Version: v1.0.0`. |
| [`app-footer-v1.0.1-rehearsal.jpg`](app-footer-v1.0.1-rehearsal.jpg) | The same footer after the rehearsal of the live change: one line in `src/backend/config/version.js`, then a rolling update. A probe sending requests back to back (about 8 per second) during the five minutes of that rolling update saw 2379 answers, all HTTP 200, with both versions answering in turn. |
| [`health-endpoint.png`](health-endpoint.png) | `GET /health`: status, version string, pod name, uptime. |
| [`metrics-endpoint.png`](metrics-endpoint.png) | `GET /metrics` in Prometheus text format (request totals, latency histogram, error counters, process and Node.js metrics). |
