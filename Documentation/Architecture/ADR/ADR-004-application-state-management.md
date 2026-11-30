# ADR-004 — Application State Management

**Status:** Accepted and implemented in Phase 02

## Context

iOS has multiple feature states per window. The Agent has a local lifecycle and a separate session status.

## Decision

Own MainActor Observation models by feature and scene. Use typed routes with NavigationStack on iOS and native Settings on macOS. Re-read authoritative session state on invalidation events.

## Alternatives considered

Use one global observable object, or distribute business state across SwiftUI views.

## Consequences

Selection, navigation, settings and lifecycle can be tested separately. UI tasks own cancellation when a scene is removed.

## Trade-offs

Temporary data lives for the process. Event notifications are suitable for refresh and have bounded delivery.
