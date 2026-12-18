# AgriSphere API (Node.js + Express). Build from the repo root:
#   docker build -f docker/backend.Dockerfile -t agrisphere-api .
ARG NODE_IMAGE=node:22-alpine

# ---- stage 1: production dependencies only, installed exactly from the lock file
FROM ${NODE_IMAGE} AS deps
WORKDIR /app/backend
COPY src/backend/package.json src/backend/package-lock.json ./
# Then drop what never runs on Alpine: the glibc and wasm builds of sharp (the musl build is kept),
# source maps, TypeScript type files and markdown docs.
RUN --mount=type=cache,target=/root/.npm \
    npm ci --omit=dev --no-audit --no-fund \
 && rm -rf node_modules/@img/sharp-linux-x64 node_modules/@img/sharp-libvips-linux-x64 \
           node_modules/@img/sharp-wasm32 \
 && find node_modules -type f \( -name '*.map' -o -name '*.d.ts' -o -name '*.d.mts' \
         -o -name '*.d.cts' -o -name '*.md' \) -delete

# ---- stage 2: runtime image without npm/yarn, running as the unprivileged "node" user
FROM ${NODE_IMAGE} AS runtime
LABEL org.opencontainers.image.title="agrisphere-api" \
      org.opencontainers.image.description="AgriSphere REST API"
ENV NODE_ENV=production \
    PORT=5000
# tini runs as PID 1: forwards SIGTERM to node (graceful rolling updates) and reaps zombies.
# npm, corepack and yarn are not needed at runtime, so they are removed (smaller image, fewer CVEs).
RUN apk add --no-cache tini \
 && rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
           /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
           /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-*
WORKDIR /app/backend
# Layers go from least to most often changed, so a normal release only adds the small
# last layer (the backend code) and the cluster downloads about a megabyte per deploy.
# stock crop and machine photos served on /stock (the same files the mobile app ships)
COPY src/assets/photos /app/assets/photos
COPY --from=deps /app/backend/node_modules ./node_modules
# code stays owned by root (read-only for the app); only the upload folder is writable
RUN mkdir -p uploads && chown node:node uploads
COPY src/backend/ ./
USER node
EXPOSE 5000
HEALTHCHECK --interval=15s --timeout=3s --start-period=60s --retries=3 \
  CMD wget -qO- http://127.0.0.1:5000/health > /dev/null || exit 1
ENTRYPOINT ["/sbin/tini", "--"]
CMD ["node", "server.js"]
