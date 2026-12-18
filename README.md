# AgriSphere: CI/CD, Kubernetes and Observability (DevOps Project Phase 2)

[![CI/CD](https://github.com/Farhanulhaq19/agrisphere-devops/actions/workflows/cicd.yml/badge.svg?branch=main)](https://github.com/Farhanulhaq19/agrisphere-devops/actions/workflows/cicd.yml)

AgriSphere is a farming platform for Pakistan with four Part 1 modules: **farmer** (crops, tasks,
fertilizer plans), **warehouse owner** (cold and dry storage, bookings, receipts), **machinery
owner** (tractor and harvester rental, schedules, earnings) and the **marketplace** (listings,
offers, cart, orders, mandi rates). It is a Flutter web app with a Node.js / Express REST API and
MongoDB.

This repository is the MVP of the DevOps phase: every merge to `main` is linted, tested, built into
container images, scanned, pushed to GitHub Container Registry and rolled out to Kubernetes with no
manual step and no downtime, and the running system is watched with Prometheus, Loki and Grafana.

| Deliverable | Where |
|---|---|
| Repository | <https://github.com/Farhanulhaq19/agrisphere-devops> |
| Live app (public URL) | shown by every deploy: the run's **Deploy to Kubernetes** summary and the repository's **Environments > production > View deployment** (or run `.\scripts\live-url.ps1`) |
| Version check | `<live URL>/health` and the footer of every page: `App Version: v1.0.0` |
| Metrics | `<live URL>/metrics` (Prometheus text format) |
| Grafana | public read-only link printed by the deploy, or <http://localhost:30300>; dashboard JSON: [`monitoring/grafana/dashboards/agrisphere-overview.json`](monitoring/grafana/dashboards/agrisphere-overview.json) |
| Alert rules | [`monitoring/grafana/provisioning/alerting/alert-rules.yml`](monitoring/grafana/provisioning/alerting/alert-rules.yml) (Grafana) and [`monitoring/prometheus/alert-rules.yml`](monitoring/prometheus/alert-rules.yml) (Prometheus) |
| Architecture diagram | [`docs/architecture.svg`](docs/architecture.svg) (and the Mermaid diagram below) |
| Screenshots | [`docs/screenshots/`](docs/screenshots/README.md) |
| Demo video (3-5 min) | _link to be added_ |

---

## Contents

1. [Architecture](#architecture)
2. [Repository layout](#repository-layout)
3. [Run locally with Docker Compose](#run-locally-with-docker-compose)
4. [Kubernetes deployment](#kubernetes-deployment)
5. [CI/CD pipeline](#cicd-pipeline)
6. [Live change verification](#live-change-verification)
7. [Observability](#observability)
8. [API documentation](#api-documentation)
9. [One-time setup for the repository owner](#one-time-setup-for-the-repository-owner)
10. [Security measures](#security-measures)
11. [Known limitations](#known-limitations)
12. [Team contributions](#team-contributions)

---

## Architecture

![Architecture: GitHub, CI/CD, registry, Kubernetes and monitoring](docs/architecture.svg)

```mermaid
flowchart LR
  dev[Developer] -->|feature branch and pull request| repo[GitHub repository<br/>branch protection, secrets]
  repo -->|merge = push to main| lint
  subgraph gha [GitHub Actions on GitHub-hosted runners]
    lint[Lint] --> test[Unit tests] --> build[Docker build] --> scan[Trivy scan] --> push[Push]
  end
  push -->|agrisphere-api, agrisphere-web<br/>tags: short SHA and latest| ghcr[(ghcr.io)]
  push --> deploy
  subgraph laptop [Laptop: Docker Desktop]
    deploy[Deploy job<br/>self-hosted runner] -->|kubectl apply -k<br/>rolling update| cluster
    subgraph cluster [minikube Kubernetes cluster]
      subgraph appns [namespace agrisphere]
        tunnel[cloudflared] --> web[web: nginx x2]
        web --> api[api: Node.js x2]
        api --> mongo[(MongoDB StatefulSet)]
      end
      subgraph monns [namespace monitoring]
        prom[Prometheus]
        loki[Loki]
        promtail[Promtail]
        grafana[Grafana]
        nodeexp[node-exporter]
        ksm[kube-state-metrics]
      end
    end
  end
  ghcr -->|image pull| cluster
  users[Users and evaluator] -->|https://*.trycloudflare.com| edge[Cloudflare edge] --> tunnel
  prom -->|scrape /metrics| api
  prom --> nodeexp
  prom --> ksm
  promtail -->|container logs| loki
  grafana --> prom
  grafana --> loki
```

**How a change reaches users.** A developer pushes a feature branch and opens a pull request. The
pipeline runs lint, unit tests, the Docker builds and the vulnerability scan on GitHub-hosted runners;
branch protection only allows the merge when those checks pass and the pull request is approved.
The merge is a push to `main`, which runs the same stages again and then pushes both images to
`ghcr.io` with the short commit SHA and `latest` as tags. The last job runs on a self-hosted runner
on the laptop that hosts the minikube cluster: it points the Kubernetes manifests at the new SHA tag,
applies them, waits for the rolling update and reads the version back from the running app.

**How users reach the app.** A `cloudflared` pod inside the cluster opens an outbound Cloudflare quick
tunnel, so the app gets a public `https://<random>.trycloudflare.com` address with no router setup,
no open ports and no account. The tunnel sends requests to the `agrisphere-web` Service; nginx in the
web pods serves the Flutter files and forwards `/api`, `/socket.io`, `/uploads`, `/stock`, `/health`,
`/ready` and `/metrics` to the `agrisphere-api` Service (ClusterIP, only reachable inside the cluster).
The same web Service is also a NodePort (`30080`) for access from the laptop.

**Why this hosting.** Every part is free: GitHub Actions minutes and GHCR storage are free for public
repositories, minikube runs on the laptop, and Cloudflare quick tunnels need no account. The trade-off
is that the live URL is only up while the laptop is on (see [Known limitations](#known-limitations)).

---

## Repository layout

```text
.
├── src/                      application source (Flutter web app at the root of src/)
│   ├── lib/  web/  assets/   Flutter app; the footer widget is lib/presentation/shared/widgets/version_footer.dart
│   ├── test/                 Flutter widget tests
│   └── backend/              Node.js / Express API
│       ├── config/version.js     the release name shown on the site: the one-line change
│       ├── middleware/metrics.middleware.js   Prometheus metrics
│       ├── routes/ops.routes.js  /health, /ready, /api/version, /metrics
│       └── test/                 unit tests (node --test)
├── docker/
│   ├── backend.Dockerfile    multi-stage: production npm install, then a slim runtime as user "node"
│   ├── frontend.Dockerfile   multi-stage: Flutter SDK build, then nginx as user 101
│   └── nginx/default.conf.template   static files + reverse proxy to the API
├── docker-compose.yml        API + MongoDB + web on one machine
├── k8s/                      application manifests (kustomize): namespace, ConfigMap, MongoDB,
│                             API, web, Cloudflare tunnel, PodDisruptionBudgets, Secret template
├── monitoring/               Prometheus, Loki, Promtail, Grafana: configs, dashboard JSON, alert rules
│   └── k8s/                  their Kubernetes manifests
├── scripts/                  deploy.ps1, cluster-up.ps1, setup-runner.ps1, live-url.ps1, demo-traffic.ps1
├── .github/
│   ├── workflows/cicd.yml    the pipeline
│   ├── branch-protection.json   rules for main (applied with one gh command)
│   ├── pull_request_template.md
│   └── dependabot.yml
└── docs/                     architecture diagram and screenshots
```

---

## Run locally with Docker Compose

Needs only Docker Desktop. From the repository root:

```powershell
docker compose up --build
```

| What | URL |
|---|---|
| Web app (and `/api` through nginx) | <http://localhost:8080> |
| API directly | <http://localhost:5050/health> |
| Prometheus metrics | <http://localhost:8080/metrics> |

The first build compiles the Flutter app inside Docker, which downloads the Flutter SDK once (CI does
the same). To package a web build you already made with your own Flutter SDK instead:

```powershell
cd src; flutter build web --release --dart-define=API_HOST=same-origin; cd ..; $env:WEB_BUNDLE='prebuilt'; docker compose up --build
```

Demo accounts and sample data (the script prints the logins):

```powershell
docker compose exec api node scripts/seed-demo.js
```

Settings such as passwords and ports can go in a `.env` file next to `docker-compose.yml`
(see [`.env.example`](.env.example)); every value has a local default, so `.env` is optional.
`docker compose down -v` stops everything and deletes the local database.

---

## Kubernetes deployment

The cluster is a single-node [minikube](https://minikube.sigs.k8s.io/) cluster (Docker driver,
containerd) on the laptop. All manifests use [kustomize](https://kustomize.io/), built into kubectl.

| Object | Name | Details |
|---|---|---|
| Namespace | `agrisphere` | Pod Security Admission `restricted` (enforced) |
| ConfigMap | `agrisphere-config` | port, CORS, demo mode, API address for nginx |
| Secret | `agrisphere-secrets` | `MONGO_URI` (database connection string), `JWT_SECRET`, MongoDB root login, optional mail settings; made by the deploy job from GitHub repository secrets, never stored in git ([template](k8s/secret.example.yaml)) |
| Secret | `ghcr-pull` | registry login used only while a deploy runs |
| StatefulSet + headless Service | `mongo` | MongoDB 8.0, 2 GiB volume, TCP probes |
| Deployment | `agrisphere-api` | 2 replicas, port 5000, startup / readiness (`/ready`: database connected) / liveness (`/health`) probes, CPU and memory requests and limits, read-only root filesystem |
| Service | `agrisphere-api` | ClusterIP 5000 (inside the cluster only) |
| PersistentVolumeClaim | `agrisphere-uploads` | photos uploaded by users, shared by the API pods |
| Deployment | `agrisphere-web` | 2 replicas, nginx on port 8080 as user 101, `/healthz` probes |
| Service | `agrisphere-web` | NodePort 80 -> 8080, node port 30080 |
| Deployment | `cloudflared` | Cloudflare quick tunnel: the public HTTPS URL |
| PodDisruptionBudget | `agrisphere-api`, `agrisphere-web` | at least one pod of each stays up |

**Zero-downtime rolling updates.** Both Deployments use `maxSurge: 1` and `maxUnavailable: 0`: a new
pod starts first and only receives traffic once its readiness probe passes (for the API: MongoDB is
connected). An old pod then gets a short `preStop` pause, so the Service stops sending it new requests,
and on `SIGTERM` the API reports not-ready, finishes open requests, closes its database connection and
exits. `tini` runs as PID 1 in the API image so the signal reaches Node.js.

**Live updates across the two API pods.** Socket.IO only knows the sockets of its own pod, so every live
event (chat messages, notifications, "availability changed") is also written to a small capped MongoDB
collection, `realtime_events`; each pod follows it with a tailable cursor and replays the events of the
other pod to its own sockets (see [`realtime.service.js`](src/backend/services/realtime.service.js)).
It needs nothing besides the MongoDB the API already uses, and the demo check (NFR-02) passes with two pods.
Booking locks (`utils/lock.js`) are MongoDB-backed in the same way, so two pods never double-book a slot.

Run it yourself (the pipeline does exactly this on the self-hosted runner):

```powershell
.\scripts\cluster-up.ps1 -LoadImages
```

```powershell
.\scripts\deploy.ps1 -Tag latest
```

```powershell
.\scripts\live-url.ps1
```

The cluster starts empty. To load the demo accounts and sample data (the script prints the logins):

```powershell
kubectl --context agrisphere -n agrisphere exec deploy/agrisphere-api -- node scripts/seed-demo.js
```

`cluster-up.ps1` creates the `agrisphere` minikube profile (4 CPUs, 5 GB) with the node ports published
on `127.0.0.1`. `deploy.ps1` creates the Secrets (keeping existing values), applies `k8s/` and
`monitoring/`, waits for the rollouts (and stops at once on a crash loop or a refused image pull),
checks the live version and prints the public URLs.

---

## CI/CD pipeline

File: [`.github/workflows/cicd.yml`](.github/workflows/cicd.yml). Third-party actions are pinned to a
full commit SHA.

| Stage | Job | Runs on | What it does |
|---|---|---|---|
| 1 | **Lint** | GitHub-hosted | ESLint and a syntax check of every backend file, `dart analyze`, hadolint on both Dockerfiles, kubeconform on the built `k8s/` and `monitoring/` manifests, actionlint on the workflow |
| 2 | **Unit tests** | GitHub-hosted | backend `npm test` (node test runner), Flutter `flutter test` |
| 3 | **Docker build** (api, web) | GitHub-hosted | Buildx with the GitHub Actions layer cache; the image is kept as a job artifact |
| 4 | **Vulnerability scan** (api, web) | GitHub-hosted | Trivy: HIGH and CRITICAL report in the log and in the Security tab; the job fails on any CRITICAL vulnerability that has a fix |
| 5 | **Push to registry** (api, web) | GitHub-hosted | pushes the scanned image to `ghcr.io/farhanulhaq19/agrisphere-api` and `-web` as `<short SHA>` and `latest` |
| 6 | **Deploy to Kubernetes** | self-hosted (laptop) | `scripts/deploy.ps1`: Secrets from repository secrets, `kubectl apply -k`, rolling update, live version check, public URL in the job summary and on the `production` environment |

- **Pull requests to `main`** run stages 1-4. They are the required checks of the branch protection.
- **Pushes to `main`** (a merged pull request) run all six stages. Stages 5-6 never run for pull requests,
  so code from a pull request never reaches the registry or the laptop.
- Only one deploy runs at a time (`concurrency: deploy-production`).

**Repository secrets** (Settings > Secrets and variables > Actions):

| Secret | Used for | Needed |
|---|---|---|
| `JWT_SECRET` | signs login tokens | yes |
| `MONGO_ROOT_PASSWORD` | MongoDB root password (kept after the first deploy) | yes |
| `GRAFANA_ADMIN_PASSWORD` | Grafana `admin` login | yes |
| `EMAIL_USER`, `EMAIL_PASS` | SMTP account that sends one-time codes | no |
| `ADMIN_EMAILS` | e-mail addresses that get the admin role | no |

`GITHUB_TOKEN` is provided by GitHub: it pushes the images and lets the cluster pull them during a
deploy. If a secret is missing, `deploy.ps1` makes a random value once and keeps it.

**Branch protection on `main`** ([`.github/branch-protection.json`](.github/branch-protection.json)):
pull request with one approval, the six checks above must pass on an up-to-date branch, resolved
conversations, no force pushes, no deletion, and the rules also apply to administrators, so nobody
can commit to `main` directly.

---

## Live change verification

The version string lives in one place, [`src/backend/config/version.js`](src/backend/config/version.js):

```js
module.exports = 'App Version: v1.0.0';
```

It is returned by `GET /health` and `GET /api/version`, exported as the `agrisphere_app_info` metric
and shown in the footer of every page of the web app, which reads `/api/version` when the page loads
and again every 30 seconds.

During the evaluation:

1. Change that one line to `module.exports = 'App Version: v1.0.1 - Live Change Verified';`
   (on a branch, or in the GitHub web editor with "Create a new branch for this commit and start a pull request").
2. Open the pull request, let the checks pass, approve and merge it.
3. Watch **Actions > CI/CD**: Lint -> Unit tests -> Docker build -> Vulnerability scan -> Push to registry -> Deploy to Kubernetes.
4. Refresh the live URL: the footer and `/health` show `App Version: v1.0.1 - Live Change Verified`.
   A page that stays open switches to the new text by itself within 30 seconds.

With a terminal at hand:

```powershell
git switch -c release/v1.0.1
```

```powershell
$f = Resolve-Path src\backend\config\version.js; [IO.File]::WriteAllText($f, ([IO.File]::ReadAllText($f) -replace 'v1\.0\.0', 'v1.0.1 - Live Change Verified'))
```

```powershell
git commit -am "release: v1.0.1"; git push -u origin release/v1.0.1; gh pr create --fill
```

To show that the rollout has no downtime, keep traffic running while it happens; the count of
`no answer` and `5xx` results stays at zero:

```powershell
.\scripts\demo-traffic.ps1 -Seconds 600
```

---

## Observability

### Application metrics (`GET /metrics`)

Made with [prom-client](https://github.com/siimp/prom-client) in
[`metrics.middleware.js`](src/backend/middleware/metrics.middleware.js). Every series carries the label
`service="agrisphere-api"`; routes are recorded by their template (`/api/agri/listings/:id`), so the
number of series stays small.

| Metric | Type | Labels |
|---|---|---|
| `http_requests_total` | counter | `method`, `route`, `status_code` |
| `http_request_duration_seconds` | histogram (5 ms to 10 s) | `method`, `route`, `status_code` |
| `http_request_errors_total` | counter (4xx and 5xx) | `method`, `route`, `status_class` |
| `agrisphere_app_info` | gauge, always 1 | `version` |
| `process_*`, `nodejs_*` | default Node.js process metrics | |

### Scraping, logs and dashboards

| Component | Role |
|---|---|
| Prometheus | scrapes the API pods (found through Kubernetes service discovery and the `prometheus.io/*` pod annotations), the kubelet and cAdvisor (CPU and memory of every container), node-exporter (the node) and kube-state-metrics (Deployments, pods, restarts); 7 days of data |
| Loki | stores the logs of every container |
| Promtail | DaemonSet that reads `/var/log/pods` on the node and sends the logs to Loki with `namespace`, `pod`, `container` and `app` labels |
| Grafana | data sources, dashboard and alert rule are loaded from the files in `monitoring/` at start-up; anonymous visitors can view, `admin` can edit |

Dashboard **AgriSphere - Service Overview**
([JSON](monitoring/grafana/dashboards/agrisphere-overview.json)):

- running version, requests per second, 5xx error rate, P95 latency, ready pods
- request rate by route, latency P50 / P95 / P99
- 5xx error rate with the 5 % alert threshold, 4xx and 5xx errors per second
- CPU and memory by pod, node CPU and memory, Deployment replicas during rolling updates
  (rollouts are marked on the time series)
- alert list and a live Loki log panel for all AgriSphere containers, with an app filter and a search box

![Grafana dashboard: AgriSphere - Service Overview](docs/screenshots/grafana-dashboard.png)

More screenshots (alert rules, Prometheus targets and alerts, the version footer, `/health`, `/metrics`):
[`docs/screenshots/`](docs/screenshots/README.md).

### Alerts

| Rule | Condition | Where |
|---|---|---|
| **AgriSphere high 5xx error rate** | more than 5 % of API requests answer 5xx, for 2 minutes (the `/health` and `/ready` probe calls are not counted, so a rolling update cannot trigger it) | Grafana alerting and Prometheus |
| AgriSphereApiDown | no API pod answers the scrape for 1 minute | Prometheus |
| AgriSphereHighLatencyP95 | P95 above 1 second for 5 minutes | Prometheus |
| AgriSpherePodRestarting | a pod restarted more than twice in 15 minutes | Prometheus |
| AgriSphereMemoryNearLimit | a container uses over 90 % of its memory limit | Prometheus |

To see the 5xx alert go from Pending to Firing, send traffic where 20 % of the calls hit the test
endpoint `GET /api/test-error` (it answers 500 only because the cluster sets `ALLOW_TEST_ERRORS=true`):

```powershell
.\scripts\demo-traffic.ps1 -ErrorPercent 20 -Seconds 300
```

Local addresses: Grafana <http://localhost:30300>, Prometheus <http://localhost:30900> (Status > Targets
and Alerts). `.\scripts\live-url.ps1 -GrafanaPassword` prints the public Grafana link and the admin login.

---

## API documentation

Base URL: the live URL (nginx forwards the paths below to the API) or `http://localhost:5050` with
Docker Compose. Bodies are JSON. Calls marked **auth** need `Authorization: Bearer <token>`; the token
comes from `POST /api/auth/login` or `/api/auth/signup`.

### Operations

| Method and path | Answer |
|---|---|
| `GET /health` | `200 {"status":"ok","version":"App Version: v1.0.0","pod":"...","uptimeSeconds":12,"startedAt":"..."}`: liveness, never touches the database |
| `GET /ready` | `200` when MongoDB is connected and the pod is not shutting down, else `503 {"ready":false,"db":"...","stopping":false}` |
| `GET /api/version` | `200 {"version":"App Version: v1.0.0","pod":"..."}`: read by the web footer |
| `GET /api/health` | API and database status, used by the mobile app |
| `GET /metrics` | Prometheus text format |
| `GET /api/test-error` | `500` when `ALLOW_TEST_ERRORS=true` (to test the alert), otherwise `404` |

### Accounts (`/api/auth`)

| Method and path | Purpose |
|---|---|
| `POST /signup` | create an account |
| `POST /send-otp`, `POST /verify-email` | send and check a one-time code |
| `POST /login` | returns the account, including the `token` for later calls |
| `POST /forgot-password`, `POST /reset-password` | password reset with a one-time code |
| `POST /change-password` | **auth** |
| `POST /switch-role`, `POST /add-role`, `POST /remove-role` | **auth**: one account can hold several roles |
| `PUT /account`, `GET /me` | **auth**: profile |

### Farmer (`/api/agri`)

| Method and path | Purpose |
|---|---|
| `GET /dashboard` | **auth**: data for the farmer home screen |
| `GET /crops`, `POST /crops`, `GET/PATCH/DELETE /crops/:id` | **auth**: crop records |
| `POST /crops/:id/tasks/:tid/toggle` | **auth**: mark a crop task done |
| `GET /fertilizer-plan?crop=Wheat&acres=5` | fertilizer amounts and cost for a crop |

### Marketplace (`/api/agri`)

| Method and path | Purpose |
|---|---|
| `GET /market-home`, `GET /listings`, `GET /listings/:id`, `GET /sellers/:id` | browse products and sellers |
| `POST /listings`, `PATCH/DELETE /listings/:id` | **auth**: sell produce or inputs |
| `GET /mandi-rates`, `GET /market-average`, `GET /market-insight` | market prices |
| `POST /listings/:id/offers`, `GET /offers`, `GET /offers/:id`, `PATCH /offers/:id/respond`, `PATCH /offers/:id/cancel` | **auth**: price offers |
| `GET/POST /cart`, `GET /cart/count`, `PATCH/DELETE /cart/:id` | **auth**: cart |
| `POST /orders`, `GET /orders`, `GET /orders/sales`, `GET /orders/:id` | **auth**: orders as buyer and seller |
| `PATCH /orders/:id/status`, `POST /orders/:id/cancel`, `POST /orders/:id/review` | **auth**: order life cycle |
| `GET /payment-info`, `POST /orders/:id/payment-proof`, `PATCH /orders/:id/payment` | **auth**: payment proof and confirmation |

### Warehouse (`/api/agri`)

| Method and path | Purpose |
|---|---|
| `GET /warehouses`, `GET /warehouses/options`, `GET /warehouses/:id`, `GET /warehouses/:id/calendar` | find storage and free space by date |
| `POST /warehouses/:id/request` | **auth**: request storage space (a hold until the owner answers) |
| `GET /storage-bookings/mine`, `GET /storage-bookings/:id`, `PATCH /storage-bookings/:id/cancel` | **auth**: farmer's bookings |
| `POST /storage-bookings/:id/pay`, `POST /storage-bookings/:id/rate`, `POST /storage-bookings/:id/sell` | **auth**: pay, rate, sell stored crop on the marketplace |
| `GET /storage-bookings/:id/receipt`, `GET /receipts/storage/:id/:code` | storage receipt and its public check |
| `GET /warehouse-owner/dashboard`, `/usage`, `/payments`, `/bookings` | **auth**: owner views |
| `GET/POST /warehouse-owner/warehouses`, `PUT/DELETE /warehouse-owner/warehouses/:id` | **auth**: manage warehouses |
| `GET/POST /warehouse-owner/labour`, `PUT/DELETE /warehouse-owner/labour/:id` | **auth**: manage staff |
| `PATCH /storage-bookings/:id/respond`, `/stored`, `/release`, `POST /storage-bookings/:id/readings`, `/tasks`, `/mark-paid` | **auth**: owner side of a booking |

### Machinery (`/api/agri`)

| Method and path | Purpose |
|---|---|
| `GET /machinery`, `GET /machinery/categories`, `GET /machinery/:id` | browse machines and booked slots |
| `POST /machinery/:id/book` | **auth**: book a machine for a time slot |
| `GET /machinery-bookings/mine`, `GET /machinery-bookings/:id`, `PATCH /machinery-bookings/:id/cancel` | **auth**: farmer's bookings |
| `POST /machinery-bookings/:id/pay`, `PATCH /machinery-bookings/:id/payment`, `POST /machinery-bookings/:id/rate` | **auth**: payment and rating |
| `GET /machinery-owner/dashboard`, `/bookings`, `/schedule`, `/earnings`, `/usage` | **auth**: owner views |
| `GET/POST /machinery-owner/machines`, `PUT/DELETE /machinery-owner/machines/:id`, `PATCH /machinery-owner/machines/:id/status` | **auth**: manage the fleet |
| `GET/POST /machinery-owner/technicians`, `PUT/DELETE /machinery-owner/technicians/:id` | **auth**: manage operators |
| `GET/POST /machinery-owner/maintenance`, `PATCH /machinery-owner/maintenance/:id/done` | **auth**: maintenance log |
| `PATCH /machinery-bookings/:id/respond`, `/progress`, `/location`, `/mark-paid` | **auth**: owner side of a booking |

Errors come back as `{"message": "..."}` with `400` (invalid input), `401` (not logged in), `403`
(wrong role), `404`, `409` (for example a slot that was just booked by someone else) or `5xx`.

---

## One-time setup for the repository owner

Each step is one PowerShell command, run from the repository folder.

1. Create the public repository and push the first commit (afterwards every change goes through a pull request):

   ```powershell
   gh repo create Farhanulhaq19/agrisphere-devops --public --source . --remote origin --description "AgriSphere: CI/CD, Kubernetes and observability"
   ```

2. Repository secrets (random values; nobody needs to know them, `live-url.ps1 -GrafanaPassword` shows the Grafana one):

   ```powershell
   foreach ($s in 'JWT_SECRET','MONGO_ROOT_PASSWORD','GRAFANA_ADMIN_PASSWORD') { $b = New-Object byte[] 30; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); [Convert]::ToBase64String($b).Replace('+','A').Replace('/','B').Replace('=','') | gh secret set $s -R Farhanulhaq19/agrisphere-devops }
   ```

3. Branch protection for `main`:

   ```powershell
   gh api -X PUT repos/Farhanulhaq19/agrisphere-devops/branches/main/protection --input .github/branch-protection.json
   ```

   Working alone? Then nobody else can approve, so set the number of approvals to 0 (the checks stay required):

   ```powershell
   gh api -X PATCH repos/Farhanulhaq19/agrisphere-devops/branches/main/protection/required_pull_request_reviews -F required_approving_review_count=0
   ```

4. Pull requests from forks must wait for your approval before any workflow runs (protects the self-hosted runner):

   ```powershell
   gh api -X PUT repos/Farhanulhaq19/agrisphere-devops/actions/permissions/fork-pr-contributor-approval -f approval_policy=all_external_contributors
   ```

5. Cluster and runner on the laptop:

   ```powershell
   .\scripts\cluster-up.ps1 -LoadImages
   ```

   ```powershell
   .\scripts\setup-runner.ps1
   ```

   On a slow connection, `.\scripts\setup-runner.ps1 -DownloadOnly` fetches and checks the 70 MB runner package
   in advance (it works before the repository exists); run the script again without the switch to register it.

   ```powershell
   & "$env:USERPROFILE\actions-runner\run.cmd"
   ```

6. Run the pipeline once well before the evaluation. The first deploy downloads the whole images into
   the cluster, which can take a long time on a slow connection; later deploys only download the
   layer that changed (about a megabyte for a backend change):

   ```powershell
   gh workflow run cicd.yml -R Farhanulhaq19/agrisphere-devops --ref main
   ```

Before a demo: start Docker Desktop, then `.\scripts\cluster-up.ps1`, then the runner (`run.cmd`), and
check the URLs with `.\scripts\live-url.ps1`.

---

## Security measures

- No secrets in git: `.gitignore` blocks `.env`, keys and service-account files; Kubernetes Secrets are
  made at deploy time from GitHub repository secrets through temporary files that are deleted at once;
  the registry login used by the cluster is removed when the deploy ends.
- Containers run as non-root users (API `node` 1000, nginx 101, MongoDB 999, Grafana 472, and so on)
  with `allowPrivilegeEscalation: false`, all Linux capabilities dropped, `RuntimeDefault` seccomp and a
  read-only root filesystem where the program allows it. The exceptions are in `monitoring`: Promtail
  runs as root with only `DAC_READ_SEARCH` to read the node's log files, and node-exporter reads the
  host's `/proc` and `/sys`. The `agrisphere` namespace enforces the Pod Security Standard `restricted`.
- The API image has no npm, npx or yarn; only production dependencies are installed, straight from
  the lock file. The Flutter SDK download is checked against its SHA-256.
- Trivy blocks images with fixable CRITICAL vulnerabilities; results appear in the Security tab.
- The API Service is ClusterIP only; the only public entry is the tunnel to nginx. HTTP security
  headers come from Helmet (API) and nginx. Request bodies are checked against NoSQL injection.
- Workflow permissions are read-only by default and widened per job (`packages: write` only for the
  push job). Third-party actions are pinned to commit SHAs. Jobs on the self-hosted runner only run for
  pushes to `main`.

---

## Known limitations

- **The live URL needs the laptop.** The cluster, the runner and the tunnel run on one laptop; when it
  sleeps, the site is down. A Cloudflare quick tunnel gets a new random address whenever its pod starts
  again. Normal releases keep it, but if the laptop sleeps long enough for Cloudflare to drop the tunnel
  (the tunnel pod then logs "Tunnel not found"), the pod restarts after 10 minutes and gets a new
  address. Keep the laptop awake and plugged in during the evaluation, and read the current address with
  `.\scripts\live-url.ps1`. A named Cloudflare tunnel on your own domain would give a fixed address.
- **Single node, single database.** MongoDB is one replica, and the uploads volume is ReadWriteOnce, which
  works because all pods share the one node. More nodes would need a MongoDB replica set and shared
  (ReadWriteMany) or object storage.
- **Demo settings.** `DEV_MODE=true` shows one-time codes in API answers so the demo works without
  e-mail, `SEED_DEMO_DATA=true` loads sample data, and `ALLOW_TEST_ERRORS=true` enables the alert test
  endpoint. Set all three to `false` in `k8s/configmap.yaml` (and add the `EMAIL_*` secrets) for real use.
- `prom-client` is in maintenance mode upstream; moving to its successor is a planned follow-up.

---

## Team contributions

| Member | Roll number | Contribution |
|---|---|---|
| _Name 1_ | _roll no._ | _e.g. Dockerfiles and Docker Compose_ |
| _Name 2_ | _roll no._ | _e.g. Kubernetes manifests and rolling updates_ |
| _Name 3_ | _roll no._ | _e.g. CI/CD pipeline and security scanning_ |
| _Name 4_ | _roll no._ | _e.g. Prometheus, Loki, Grafana dashboard and alerts_ |
