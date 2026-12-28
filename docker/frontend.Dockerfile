# AgriSphere web app: the Flutter web build served by nginx as a non-root user. Build from the repo root:
#   docker build -f docker/frontend.Dockerfile -t agrisphere-web .
# Quicker local build that packages a bundle already made with the Flutter SDK on your machine
# (cd src; flutter build web --release --dart-define=API_HOST=same-origin):
#   docker build -f docker/frontend.Dockerfile --build-arg WEB_BUNDLE=prebuilt -t agrisphere-web .
ARG FLUTTER_VERSION=3.47.5
ARG FLUTTER_SHA256=2132e990f236f8d22e7c6314b29a191a95b10d7cbcfec9b4e2e303d996652cbb
ARG NGINX_IMAGE=nginxinc/nginx-unprivileged:1.30-alpine
ARG WEB_BUNDLE=sdk

# ---- stage 1: Flutter SDK from the official release archive, checked against its SHA-256
FROM debian:trixie-slim AS flutter-sdk
ARG FLUTTER_VERSION
ARG FLUTTER_SHA256
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --create-home --uid 1000 builder
USER builder
WORKDIR /home/builder
RUN curl -fsSL -o flutter.tar.xz \
      "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
 && echo "${FLUTTER_SHA256}  flutter.tar.xz" | sha256sum -c - \
 && tar -xJf flutter.tar.xz \
 && rm flutter.tar.xz
ENV PATH=/home/builder/flutter/bin:$PATH \
    CI=true
RUN flutter config --no-analytics --no-cli-animations \
 && flutter precache --web --no-android --no-ios --no-linux --no-windows --no-macos

# ---- stage 2a (default, used by CI): compile the web bundle inside Docker.
# The app calls the API on its own origin; nginx forwards /api to the backend.
FROM flutter-sdk AS bundle-sdk
WORKDIR /home/builder/app
COPY --chown=builder:builder src/pubspec.yaml src/pubspec.lock ./
RUN flutter pub get --enforce-lockfile
COPY --chown=builder:builder src/analysis_options.yaml ./
COPY --chown=builder:builder src/web/ web/
COPY --chown=builder:builder src/assets/ assets/
COPY --chown=builder:builder src/lib/ lib/
RUN flutter build web --release --no-wasm-dry-run --dart-define=API_HOST=same-origin \
 && mv build/web /home/builder/web

# ---- stage 2b: reuse a bundle that was built outside Docker into src/build/web
FROM scratch AS bundle-prebuilt
COPY src/build/web /home/builder/web

FROM bundle-${WEB_BUNDLE} AS bundle

# ---- stage 3: runtime, nginx as user 101 on port 8080 (static files + reverse proxy to the API)
FROM ${NGINX_IMAGE} AS runtime
LABEL org.opencontainers.image.title="agrisphere-web" \
      org.opencontainers.image.description="AgriSphere web app (Flutter) on nginx"
# API_UPSTREAM: where /api, /socket.io, /uploads, /stock, /health and /metrics are forwarded.
# Kubernetes uses the service's full DNS name; docker compose sets api:5000.
ENV API_UPSTREAM=agrisphere-api.agrisphere.svc.cluster.local:5000 \
    NGINX_ENTRYPOINT_LOCAL_RESOLVERS=1
# Patch the OS packages of the base image: the vulnerability scan in the pipeline fails on fixable
# CRITICAL findings (nginx, brotli-libs), and a base image tag can lag a few days behind the fixes.
USER root
RUN apk upgrade --no-cache
COPY --from=bundle /home/builder/web /usr/share/nginx/html
COPY docker/nginx/default.conf.template /etc/nginx/templates/default.conf.template
USER 101
EXPOSE 8080
HEALTHCHECK --interval=15s --timeout=3s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/healthz > /dev/null || exit 1
