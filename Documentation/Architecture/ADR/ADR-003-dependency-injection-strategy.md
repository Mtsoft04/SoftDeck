# ADR-003 — Dependency Injection Strategy

**Status:** Accepted and implemented in Phase 02

## Context

The apps need replaceable repositories, clocks, identities, transport and access policy without runtime lookup.

## Decision

Instantiate typed repository ports and grouped services at each entry point. Inject mutation time, identifiers and events. Preview roots use isolated local state. Unit tests inject deterministic fixtures and policy doubles.

## Alternatives considered

Use a global dependency container, environment lookup for all services, or a dependency injection framework.

## Consequences

Tests run without platform services and each app can select its adapters. Dependencies are visible in initializers.

## Trade-offs

Composition roots contain small explicit wiring blocks. There are separate roots for the two processes.
