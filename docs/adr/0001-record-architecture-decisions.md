# 0001. Record architecture decisions

- Status: accepted
- Date: 2026-12-08

## Context

The project is maintained by a distributed team. Decisions about the runtime,
infrastructure and delivery pipeline need to be understandable by people who
were not present when they were made.

## Decision

We record significant decisions as Architecture Decision Records (ADRs), using
a lightweight format (context, decision, consequences), stored next to the code
in `docs/adr`.

## Consequences

- Reviewers can challenge a decision by reading a single short document.
- Superseded decisions are kept and linked, so the history is never lost.
