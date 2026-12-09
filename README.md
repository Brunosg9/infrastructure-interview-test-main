# posts-api

A small REST API for posts and categories (Express + TypeORM + MariaDB),
packaged to run **highly available across three availability zones on
Kubernetes**. The original assignment is kept in
[docs/assignment.md](docs/assignment.md); every decision is explained in
[docs/adr](docs/adr).

**Published image**: [`docker.io/soyinha/posts-api`](https://hub.docker.com/r/soyinha/posts-api)

```sh
docker pull docker.io/soyinha/posts-api:1.0.0
```

```text
                  ┌──────────────── kind cluster (3 worker nodes = 3 zones) ────────────────┐
 client ──HTTP──▶ │ LoadBalancer ─▶ Envoy Gateway proxy ×3 ─HTTPRoute /posts─▶ posts-api ×3+ │
                  │                 (1 per zone, PDB)                          (1+ per zone,  │
                  │                                                             HPA, PDB)     │
                  │                         migration Job (Helm hook) ─┐          │           │
                  │                                                    ▼          ▼           │
                  │                                      MariaDB (local stand-in for a        │
                  │                                      managed Multi-AZ database)           │
                  └──────────────────────────────────────────────────────────────────────────┘
```

## Contents

- [Requirements coverage](#requirements-coverage)
- [Quick start (Kubernetes)](#quick-start-kubernetes)
- [API](#api)
- [Repository layout](#repository-layout)
- [Testing](#testing)
- [Delivery pipeline](#delivery-pipeline)
- [Configuration](#configuration)
- [Private registries](#private-registries)
- [Local development](#local-development)
- [Known limitations and next steps](#known-limitations-and-next-steps)

## Requirements coverage

| Requirement                                    | Where                                                                                                                                         |
| ---------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Container image published to a public registry | [`Dockerfile`](Dockerfile), `publish` job in [`ci.yaml`](.github/workflows/ci.yaml) (Docker Hub, multi-arch, signed)                          |
| Code to deploy to Kubernetes                   | Helm chart [`charts/posts-api`](charts/posts-api), [`scripts/deploy.sh`](scripts/deploy.sh)                                                   |
| Exposed outside the cluster                    | Gateway API (Envoy Gateway) + `LoadBalancer` ([`deploy/local/gateway.yaml`](deploy/local/gateway.yaml), `HTTPRoute` in the chart)             |
| Highly available across 3 zones                | Zone topology spread, PDB, HPA, rollout without capacity loss, probes, graceful shutdown ([ADR 0004](docs/adr/0004-kubernetes-deployment.md)) |
| _Optional_: private registry authentication    | `imagePullSecrets` value, see [Private registries](#private-registries)                                                                       |
| _Optional_: build and deploy automation        | [`Makefile`](Makefile), [`scripts/`](scripts), CI/CD workflows                                                                                |
| _Optional_: reverse proxy                      | Envoy Gateway; the Service itself is `ClusterIP` only                                                                                         |
| _Optional_: test scenarios                     | Unit, integration, e2e smoke, k6 load and zone-failure tests                                                                                  |
| _Optional_: local cluster script + tests       | `make all`                                                                                                                                    |
| _Optional_: 2+ worker nodes                    | 3 workers, one per zone ([`deploy/kind/cluster.yaml`](deploy/kind/cluster.yaml))                                                              |
| _Optional_: Helm                               | [`charts/posts-api`](charts/posts-api)                                                                                                        |
| _Optional_: Terraform (local)                  | [`terraform/local`](terraform/local)                                                                                                          |

## Quick start (Kubernetes)

### Prerequisites

Linux, macOS or WSL2 with: Docker, [kind](https://kind.sigs.k8s.io/) ≥ 0.33,
kubectl, Helm ≥ 3.15, `make` and `curl`. Node.js and k6 are **not** required:
builds and load tests run in containers.

### Run everything

```sh
make all     # create the cluster, build, deploy, run smoke + load + zone-failure tests
```

or step by step:

```sh
make cluster        # kind cluster with 3 zones + metrics-server, Envoy Gateway, LoadBalancer support
make deploy         # build the image, load it into kind, deploy MariaDB and the chart
make smoke          # functional tests through the public gateway
make load           # k6: 100 req/s for 1 min; fails if p95 >= 300 ms or errors >= 1 %
make zone-failure   # take a zone down under load (MODE=drain or MODE=kill)
make down           # delete the cluster
```

`make deploy` prints the public address (`http://<gateway-ip>/posts`). The
address is reachable from the machine running Docker.

### Terraform alternative

```sh
cd terraform/local
terraform init && terraform apply   # creates the "posts-tf" cluster with everything above
```

## API

| Method | Path         | Description                                         | Public |
| ------ | ------------ | --------------------------------------------------- | ------ |
| GET    | `/posts`     | List posts (`limit` 1–100, default 20; `offset`)    | yes    |
| GET    | `/posts/:id` | Get a post with its categories                      | yes    |
| POST   | `/posts`     | Create a post: `{ "title", "text", "categories"? }` | yes    |
| GET    | `/healthz`   | Liveness                                            | no     |
| GET    | `/readyz`    | Readiness (checks the database)                     | no     |
| GET    | `/metrics`   | Prometheus metrics                                  | no     |

```sh
curl -X POST http://<gateway-ip>/posts -H 'Content-Type: application/json' \
  -d '{"title":"Hello","text":"World","categories":[{"name":"news"}]}'
```

## Repository layout

```text
src/                    application (Express + TypeORM)
  migration/            versioned schema migrations
test/unit|integration/  Jest tests
Dockerfile              multi-stage, distroless, non-root image
compose.yaml            local stack (MariaDB + migrations + API) and integration tests
charts/posts-api/       Helm chart (production defaults + values-local.yaml)
deploy/kind/            local cluster definition (3 zones)
deploy/local/           local-only platform pieces: Gateway, MariaDB
scripts/                cluster-up, deploy, test, cluster-down
tests/e2e|load|resilience/  smoke (curl), k6 load test, zone-failure test
terraform/local/        Terraform for the local environment
.github/workflows/      CI/CD and release automation
docs/adr/               architecture decision records
```

## Testing

| Suite        | Command                 | What it proves                                                                 |
| ------------ | ----------------------- | ------------------------------------------------------------------------------ |
| Unit         | `npm run test:unit`     | Routing, validation, error handling, health endpoints, config                  |
| Integration  | `make test-integration` | Real MariaDB; migrations match the entities and are reversible                 |
| Smoke (e2e)  | `make smoke`            | Deployed API works through the gateway; internal endpoints are private         |
| Load         | `make load`             | SLOs under load: p95 < 300 ms, p99 < 1 s, error rate < 1 %                     |
| Zone failure | `make zone-failure`     | SLOs hold while a whole zone is drained (`MODE=drain`) or frozen (`MODE=kill`) |

Reference results on a laptop (kind, WSL2) are in
[docs/test-results.md](docs/test-results.md).

## Delivery pipeline

- **Pull requests** ([`ci.yaml`](.github/workflows/ci.yaml)): lint, type-check,
  formatting, unit tests with coverage, production dependency audit,
  integration tests against MariaDB, Helm lint + Kubernetes schema validation,
  image build + Trivy scan, then a full deploy to a 3-zone kind cluster with
  smoke, load and zone-failure tests.
- **Main branch**: the same, then the image is published to Docker Hub as
  `sha-<commit>` (linux/amd64 + linux/arm64, SBOM and provenance attached,
  signed with cosign keyless).
- **Releases** ([`release.yaml`](.github/workflows/release.yaml)): release-please
  maintains a release PR from Conventional Commits (version, `CHANGELOG.md`,
  chart `appVersion`). Merging it tags `vX.Y.Z`, which publishes `X.Y.Z` and
  `X.Y` image tags.
- **Dependencies**: Renovate ([`renovate.json`](renovate.json)) updates npm
  packages, base image digests, GitHub Actions (pinned by digest) and the
  pinned add-on versions in `scripts/lib.sh`.

Repository secrets needed for publishing: `DOCKERHUB_TOKEN` (a Docker Hub
access token with read/write scope, never the account password) and
`RELEASE_PLEASE_TOKEN`.

Deploying a published version to a cluster:

```sh
helm upgrade --install posts-api charts/posts-api -n posts \
  --set image.tag=<version> \
  --set database.host=<database host> --wait
```

## Configuration

All configuration is read from environment variables and validated at startup.

| Variable                | Default  | Description                                  |
| ----------------------- | -------- | -------------------------------------------- |
| `PORT`                  | `3000`   | HTTP port                                    |
| `LOG_LEVEL`             | `info`   | `fatal` … `trace`, `silent`                  |
| `DB_HOST`               | required | Database host                                |
| `DB_PORT`               | `3306`   | Database port                                |
| `DB_USER`               | required | Database user                                |
| `DB_PASSWORD`           | required | Database password                            |
| `DB_NAME`               | required | Database name                                |
| `DB_POOL_SIZE`          | `10`     | Connection pool size per pod                 |
| `DB_CONNECT_TIMEOUT_MS` | `10000`  | Connection timeout                           |
| `SHUTDOWN_TIMEOUT_MS`   | `10000`  | Maximum time to drain requests after SIGTERM |

Chart values are documented inline in
[`charts/posts-api/values.yaml`](charts/posts-api/values.yaml).

## Private registries

The chart accepts references to existing `kubernetes.io/dockerconfigjson`
Secrets:

```sh
kubectl -n posts create secret docker-registry registry-credentials \
  --docker-server=<registry> --docker-username=<user> --docker-password="$REGISTRY_TOKEN"
helm upgrade --install posts-api charts/posts-api -n posts \
  --set 'imagePullSecrets[0].name=registry-credentials' ...
```

Use a read-only, scoped token. In real environments the Secret is synced
from a secret manager (External Secrets Operator) rather than created by hand,
or node-level registry credentials / workload identity are used instead.

## Local development

Requirements: Node.js 22 (see `.nvmrc`) and Docker.

```sh
make up                         # MariaDB + migrations + API at http://localhost:3000/posts
```

or with hot reload:

```sh
npm ci
cp .env.example .env
docker compose up -d db
set -a && . ./.env && set +a
npm run build && npm run migrate
npm run dev
```

Quality checks: `make check`, `make test-unit`, `make test-integration`.
Creating a migration after changing an entity:
`npm run typeorm -- migration:generate src/migration/<Name>`.

See [CONTRIBUTING.md](CONTRIBUTING.md) for conventions.

## Known limitations and next steps

- **Database**: locally a single MariaDB instance (a single point of failure by
  design). Production should use a managed Multi-AZ service (RDS/Aurora,
  Cloud SQL) with automated backups; the chart only needs `database.host` and
  a Secret.
- **Secrets**: created by scripts/Terraform locally; use External Secrets
  Operator (or Sealed Secrets) with a cloud secret manager in real environments.
- **TLS**: the local gateway listens on HTTP. Add an HTTPS listener with
  cert-manager-issued certificates in real environments.
- **Observability**: metrics are exposed but no Prometheus/Grafana stack is
  installed locally; add a `ServiceMonitor`, dashboards and SLO alerts.
- **Rebalancing**: Kubernetes does not move running pods back after a zone
  recovers; run the descheduler in production.
- **Global scale**: one region here. Multi-region would add a global load
  balancer / GeoDNS in front of regional clusters and a replicated database.
- **Remote environment**: Terraform for a cloud provider is not included.
- `prom-client` is deprecated upstream in favour of `@prometheus-io/client`
  (still 0.x); migrate once it is stable.
