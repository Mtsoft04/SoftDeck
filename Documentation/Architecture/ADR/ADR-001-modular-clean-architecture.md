# ADR-001 — Modular Clean Architecture

**Status:** Accepted and implemented in Phase 02

## Context

Phase 01 apps had observable state and ports. Agent transition rules lived in a view model and application workflows had no shared home.

## Decision

Put entities, ownership contracts and events in Models. Put repository use cases and lifecycle and connection workflows in Core. Presentation translates user input and observations. The two app roots select adapters.

## Alternatives considered

Keep feature rules in view models, or create one package per architecture layer.

## Consequences

Moving rules inward enables package tests without SwiftUI. Keeping the existing packages avoids rebuilding Xcode target structure.

## Trade-offs

The application package retains the Phase 01 configuration and OSLog façade, alongside workflow files that import only domain ports.
