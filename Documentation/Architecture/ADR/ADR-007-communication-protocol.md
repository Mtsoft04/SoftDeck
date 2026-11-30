# ADR-007 — Communication Protocol

**Status:** Accepted and implemented in Phase 02

## Context

Phase 02 needs a stable contract suitable for tests and future desktop agents.

## Decision

Use a versioned JSON envelope with typed family payloads, explicit correlations and a 64 KiB frame cap. Decode through ProtocolCodec and validate payloads. Keep the codec independent of transport.

## Alternatives considered

Adopt a binary schema dependency, or exchange dynamically typed dictionaries.

## Consequences

Fixtures document the wire format. Unknown types and unsupported versions produce typed errors. Domain entities stay separate.

## Trade-offs

JSON uses more bytes than a binary format. A future session layer must add negotiated capabilities, replay checks and operation routing.
