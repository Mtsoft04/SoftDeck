# ADR-010 — Security and Trust Architecture

**Status:** Accepted and implemented in Phase 02

## Context

Claims from a transport or envelope cannot establish peer identity or permission to execute.

## Decision

Keep device trust, pairing, authentication, authorization, permission checks, capability checks and credential storage as separate interfaces. Wire rejecting defaults and record fixed OSLog messages.

## Alternatives considered

Treat a peer identifier as a shared secret, or grant access to any transport-connected peer.

## Consequences

The current runtime cannot authorize remote actions and handles no credentials. Future adapters have explicit trust boundaries.

## Trade-offs

Production TLS, verified pairing, revocation, replay protection and Keychain handling still require implementation and protocol review.
