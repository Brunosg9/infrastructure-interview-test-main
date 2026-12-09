ARG NODE_MAJOR=22

FROM node:${NODE_MAJOR}-trixie-slim AS deps
WORKDIR /app
COPY package.json package-lock.json ./
# typescript is pulled in by TypeORM's optional ts-node peer; not needed at runtime.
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

FROM gcr.io/distroless/nodejs${NODE_MAJOR}-debian13:nonroot

ARG VERSION=dev
ARG REVISION=unknown
LABEL org.opencontainers.image.title="posts-api" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}"

ENV NODE_ENV=production \
    NODE_OPTIONS="--enable-source-maps" \
    PORT=3000

WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY package.json ./

USER 65532:65532
EXPOSE 3000

# Migrations: docker run <image> dist/migrate.js
CMD ["dist/server.js"]
