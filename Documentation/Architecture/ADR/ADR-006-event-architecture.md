# ADR-006 — Event Architecture

**Status:** Accepted and implemented in Phase 02

## Context

Mutations need typed notifications and UI consumers need cancellation and bounded memory.

## Decision

Use an actor and AsyncStream subscription leases. Retain the newest bounded window per consumer. Keep mutations explicit and let views refresh authoritative state on notifications.

## Alternatives considered

Use NotificationCenter strings, unbounded queues, or persistent event sourcing.

## Consequences

Events have deterministic publication order per subscriber after acceptance by the actor. Cancellation cleans up continuations.

## Trade-offs

Overflow drops old events. The stream has no replay or transaction-order guarantee across concurrent publishers.
