# 0003. Container image

- Status: accepted
- Date: 2026-12-08

## Context

The image runs 24/7 on shared clusters. It must be small enough to pull
quickly during scale-out, expose a minimal attack surface, and be reproducible.

## Decision

- Multi-stage Dockerfile: production dependencies and TypeScript compilation
  happen in separate `node:22-trixie-slim` stages; only `node_modules`
  (production) and `dist/` reach the final stage.
- Runtime base: `gcr.io/distroless/nodejs22-debian13:nonroot`. No shell, no
  package manager, runs as uid 65532. Application files are owned by root and
  are read-only for the process, which also allows `readOnlyRootFilesystem`
  in Kubernetes.
- The same image serves the API (`dist/server.js`, default) and the migration
  job (`dist/migrate.js`), so both are always the same version.
- Allow-list `.dockerignore`: only sources and manifests enter the build context.
- OCI labels carry version and git revision.
- Tags are immutable: `<semver>` and `sha-<short sha>`; `latest` is never
  deployed. Base image digests are pinned and updated by Renovate.
- Every image is scanned with Trivy; CI fails on fixable HIGH/CRITICAL findings.

## Consequences

- Debugging uses `kubectl debug` with an ephemeral container, since the image
  has no shell.
- Image size is ~280 MB uncompressed, of which ~210 MB is the distroless
  Node.js base (shared between releases and cached on nodes).
- TypeORM's optional `ts-node` peer makes npm treat the TypeScript compiler as a
  production dependency; it is removed explicitly in the `deps` stage.
