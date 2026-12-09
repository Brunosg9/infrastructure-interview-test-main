# 0002. Application runtime hardening

- Status: accepted
- Date: 2026-12-08

## Context

The original application was written for local development: TypeORM
`synchronize: true`, credentials in a committed `ormconfig.env`, a hard-coded
port, unstructured logs, no health endpoints, no graceful shutdown, no input
validation, unbounded listing, and end-of-life dependencies
(TypeScript 3, Node typings 9, TypeORM 0.2, MariaDB 5.5).

It must run 24/7, globally, on Kubernetes, maintained by a distributed team.

## Decision

- **Runtime**: Node.js 22 LTS, TypeScript 5 (strict), Express 5 (native async
  error propagation), TypeORM 1.x with the `mysql2` driver, MariaDB 11.4 LTS.
  npm replaces Yarn classic (frozen with `npm ci`, one less tool to install).
- **Configuration**: environment variables only, validated with zod at startup.
  The process refuses to start on invalid configuration. Secret values are
  never logged.
- **Schema**: `synchronize` is disabled. The schema is versioned in migrations
  (`src/migration`), applied by `dist/migrate.js` in a dedicated Kubernetes Job
  before the rollout. An integration test asserts migrations match the entities.
  Tables use `utf8mb4` to support every language.
- **Health**: `/healthz` (liveness, no dependencies) and `/readyz` (readiness,
  checks the database with a 1s timeout and fails during shutdown).
  Liveness intentionally ignores the database: a database outage must not make
  Kubernetes restart every pod in a loop.
- **Graceful shutdown**: on SIGTERM the pod stops reporting ready, drains
  in-flight requests, closes the connection pool and exits, bounded by
  `SHUTDOWN_TIMEOUT_MS`. HTTP keep-alive outlives typical proxy idle timeouts.
- **API safety**: strict request validation (rejects unknown fields, preventing
  mass assignment of `id`), bounded pagination (`limit` ≤ 100, default 20),
  100 KB body limit, security headers (helmet), and generic 500 responses
  (details are logged, not returned).
- **Observability**: JSON logs (pino) to stdout, Prometheus metrics on
  `/metrics` with route-template labels to bound cardinality.

## Consequences

- `GET /posts` now returns at most 20 items by default; clients needing more
  must paginate with `limit`/`offset`. This is a behaviour change.
- Schema changes require a migration (`npm run typeorm -- migration:generate`).
- `/metrics`, `/healthz` and `/readyz` share the application port; they are
  kept private by only routing `/posts` through the public gateway.
- `prom-client` is flagged as deprecated upstream in favour of
  `@prometheus-io/client` (still 0.x); migration is tracked as follow-up work.
- Remaining `npm audit` findings are moderate and limited to test tooling
  (Jest coverage dependencies), which is not shipped in the container image.
  CI gates on `npm audit --omit=dev --audit-level=high`.
