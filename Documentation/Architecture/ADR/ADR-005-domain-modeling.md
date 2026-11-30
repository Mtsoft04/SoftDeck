# ADR-005 — Domain Modeling

**Status:** Accepted and implemented in Phase 02

## Context

Profile, deck and button relationships need platform-independent invariants. The Phase 01 UUID and Codable descriptor shapes have callers.

## Decision

Add validated domain constructors and typed IDs, keeping Phase 01 encodings. Define entity-specific repository contracts. Validate ownership and optimistic snapshots inside the storage actor. Keep JSON DTOs in Networking.

## Alternatives considered

Persist Codable domain objects directly, or force all new entities through a universal generic CRUD protocol.

## Consequences

Invalid grids, occupied cells, orphan records and stale writes are rejected at the right boundary.

## Trade-offs

A durable adapter will need explicit mappings and atomic writes across aggregates. Compatibility descriptors remain available.
