# Multi-stage build:
#   deps    -> production dependencies only
#   build   -> compiles TypeScript (dev dependencies never reach the final image)
#   runtime -> distroless Node.js: no shell, no package manager, runs as non-root
#
# Base images are referenced by tag for readability; Renovate pins and updates
# their digests so builds are reproducible and patched automatically.

ARG NODE_MAJOR=22

FROM node:${NODE_MAJOR}-trixie-slim AS deps
WORKDIR /app
COPY package.json package-lock.json ./
# TypeORM declares ts-node as an optional peer, which makes npm classify the
# TypeScript compiler (and some @types packages) as production dependencies.
# They are never loaded at runtime, so they are removed explicitly (~25 MB).
RUN npm ci --omit=dev --omit=peer --ignore-scripts --no-audit --no-fund \
  && rm -rf node_modules/typescript node_modules/@types \
  && npm cache clean --force

FROM node:${NODE_MAJOR}-trixie-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts --no-audit --no-fund
COPY tsconfig.json tsconfig.build.json ./
COPY src ./src
RUN npm run build

FROM gcr.io/distroless/nodejs${NODE_MAJOR}-debian13:nonroot AS runtime

ARG VERSION=dev
ARG REVISION=unknown
LABEL org.opencontainers.image.title="posts-api" \
      org.opencontainers.image.description="Posts REST API" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}"

ENV NODE_ENV=production \
    NODE_OPTIONS="--enable-source-maps" \
    PORT=3000

WORKDIR /app
# Files stay owned by root and are read-only for the runtime user (uid 65532).
COPY --from=deps /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY package.json ./

USER 65532:65532
EXPOSE 3000

# The distroless entrypoint is `node`. Migrations run separately:
#   docker run <image> dist/migrate.js
CMD ["dist/server.js"]
