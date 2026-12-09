# posts-api

A small REST API for posts and categories (Express + TypeORM + MariaDB),
packaged to run highly available on Kubernetes.

> Work in progress: deployment documentation is added as the corresponding
> pieces land. The original assignment is kept in [docs/assignment.md](docs/assignment.md).

## API

| Method | Path         | Description                                         |
| ------ | ------------ | --------------------------------------------------- |
| GET    | `/posts`     | List posts (`limit` 1–100, default 20; `offset`)    |
| GET    | `/posts/:id` | Get a post with its categories                      |
| POST   | `/posts`     | Create a post: `{ "title", "text", "categories"? }` |
| GET    | `/healthz`   | Liveness (internal)                                 |
| GET    | `/readyz`    | Readiness, checks the database (internal)           |
| GET    | `/metrics`   | Prometheus metrics (internal)                       |

## Local development

Requirements: Node.js 22 (see `.nvmrc`) and Docker.

```sh
npm ci
cp .env.example .env            # adjust if needed
docker run -d --name posts-db -p 3306:3306 \
  -e MARIADB_ROOT_PASSWORD=root -e MARIADB_DATABASE=posts \
  -e MARIADB_USER=posts -e MARIADB_PASSWORD=change-me mariadb:11.4
set -a && . ./.env && set +a
npm run build && npm run migrate
npm run dev                     # http://localhost:3000/posts
```

Quality checks:

```sh
npm run lint && npm run typecheck && npm run format:check
npm run test:unit
npm run test:integration        # needs the DB_* variables and a running database
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for conventions and
[docs/adr](docs/adr) for architecture decisions.
