# 0004. Kubernetes deployment and high availability

- Status: accepted
- Date: 2026-12-08

## Context

The cluster has worker nodes in three availability zones. The service must
survive the loss of a node or a whole zone, and routine operations (rollouts,
node drains, cluster upgrades) must not cause errors.

## Decision

**Packaging**: a Helm chart (`charts/posts-api`) with production defaults in
`values.yaml` and per-environment overrides (`values-local.yaml`).

**Availability**

- At least 3 replicas (HPA 3–12 on CPU), never fewer than the number of zones.
- `topologySpreadConstraints`: zone spread is mandatory (`DoNotSchedule`),
  node spread best-effort; `matchLabelKeys: [pod-template-hash]` keeps each
  rollout balanced.
- PodDisruptionBudget `maxUnavailable: 1` with `unhealthyPodEvictionPolicy: AlwaysAllow`.
- RollingUpdate with `maxUnavailable: 0`.
- Startup, liveness and readiness probes; native `preStop` sleep plus
  application graceful shutdown so endpoint removal propagates before the
  process stops accepting connections.
- Service `trafficDistribution: PreferSameZone` to keep traffic in-zone
  (lower latency and cross-zone data transfer cost).

**Exposure**: Gateway API, implemented by Envoy Gateway. The `Gateway` is a
shared, platform-owned resource (3 Envoy replicas spread across zones, with a
PDB). The application only ships an `HTTPRoute` for `/posts`, so the internal
endpoints (`/healthz`, `/readyz`, `/metrics`) are never public. Gateway API was
preferred over the Ingress API: it is the actively developed standard, it
separates platform and application ownership, and the widely used
ingress-nginx controller has been retired by the Kubernetes project.

**Security**

- Namespace enforces Pod Security Admission `restricted`.
- Non-root, read-only root filesystem, all capabilities dropped,
  `RuntimeDefault` seccomp, no service account token.
- NetworkPolicy: ingress only from the gateway namespace; egress only to DNS
  and the database.
- Database credentials come from an existing Secret managed outside the chart
  (External Secrets / Sealed Secrets in real environments).

**Migrations**: a Helm `pre-install`/`pre-upgrade` hook Job runs
`dist/migrate.js` with the same image. A failed migration fails the release
before any pod of the new version starts.

**Database**: production uses a managed Multi-AZ MariaDB/MySQL service. The
local environment runs a single MariaDB StatefulSet as a stand-in
(`deploy/local/mariadb.yaml`); its availability is out of scope locally.

**Resources**: CPU requests without CPU limits (avoids CFS throttling), memory
limit as a hard ceiling and V8 heap sized below it.

## Consequences

- Migrations must be backward compatible with the previous release
  (expand/contract), because old pods keep running while the new version rolls out.
- With `DoNotSchedule` on zones, losing a zone leaves some replicas Pending
  until capacity returns; the remaining zones keep serving traffic.
- Locally the database is a single point of failure by design.
