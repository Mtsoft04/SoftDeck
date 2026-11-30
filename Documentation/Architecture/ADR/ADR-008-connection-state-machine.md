# ADR-008 — Connection State Machine

**Status:** Accepted and implemented in Phase 02

## Context

Opening a byte transport does not verify the remote peer. Retry and cancellation need observable outcomes.

## Decision

Use explicit transitions and an actor-owned coordinator. Authenticate before connected. Race each stage against injected monotonic timing, use bounded exponential backoff and propagate structured cancellation.

## Alternatives considered

Use a Boolean connected flag, or bury retry and authentication inside a transport adapter.

## Consequences

Tests can exercise failure, timeout, reconnect and cancellation without a server. Permanent authentication rejection ends the current operation.

## Trade-offs

Timeout tasks require cooperative cancellation. A future transport monitor decides when to request reconnection.
