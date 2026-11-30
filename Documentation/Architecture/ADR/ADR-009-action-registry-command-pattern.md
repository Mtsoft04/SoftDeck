# ADR-009 — Action Registry and Command Pattern

**Status:** Accepted and implemented in Phase 02

## Context

Action types can eventually come from multiple providers, with different schema and access requirements.

## Decision

Register one handler per stable type ID in an actor registry. Reject duplicate types and check authorization, permissions, capabilities, platform and configuration before invocation. Report bounded errors and typed results.

## Alternatives considered

Hard-code a dispatch switch in the Agent, or load arbitrary plugins at startup.

## Consequences

Handlers remain independently testable. The echo test handler runs in memory. The app registry starts empty.

## Trade-offs

Concurrent versions for one type ID, plugin isolation and action cancellation routing require later product decisions.
