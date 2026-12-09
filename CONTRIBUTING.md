# Contributing

Thanks for contributing! This project is maintained by people in different
countries and time zones, so we rely on written conventions rather than
tribal knowledge.

## Language

All code, comments, commit messages, pull requests and documentation are
written in **English**.

## Workflow

1. Create a branch from `main`: `feat/<short-description>`, `fix/<...>`, `chore/<...>`.
2. Keep pull requests small and focused on a single concern.
3. Every pull request must pass CI (lint, tests, image build and scan, chart lint)
   and be reviewed by at least one maintainer before merging.
4. Squash-merge is preferred; the squashed commit message must follow the
   convention below.

## Commit messages

We use [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<optional scope>): <imperative summary, max 72 chars>

<optional body explaining *why*, not *what*>
```

Common types: `feat`, `fix`, `chore`, `docs`, `test`, `refactor`, `perf`, `ci`, `build`.
Commit types drive the automated changelog and semantic versioning of releases.

## Architecture decisions

Significant decisions are recorded as ADRs in [`docs/adr`](docs/adr).
Copy [`docs/adr/template.md`](docs/adr/template.md), use the next number and
open it in the same pull request as the change it describes.

## Local development

See the [README](README.md#local-development).
