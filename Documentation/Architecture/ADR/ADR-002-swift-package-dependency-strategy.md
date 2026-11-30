# ADR-002 — Swift Package Dependency Strategy

**Status:** Accepted and implemented in Phase 02

## Context

The original eight packages used local SwiftPM references and supported iOS 17 and macOS 14.

## Decision

Retain the packages. Models is the portable inward dependency. Core, Networking, Storage and Security depend on Models. Actions also depends on Core and Security for services and policy ports. UI composition remains in app targets.

## Alternatives considered

Consolidate all code into the apps, or introduce additional packages for every port or adapter.

## Consequences

The manifests constrain product dependencies and the projects list direct imports. SwiftPM rejects cycles during resolution.

## Trade-offs

The two composition roots each list their adapter links. This keeps infrastructure out of application workflow dependencies.
