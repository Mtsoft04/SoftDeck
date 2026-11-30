# Security and trust

Authentication verifies a peer's proof against trusted local identity. Authorization separately checks whether that authenticated session can use an action. Permission and capability checks then enforce the definition's platform requirements. The default authenticator rejects every peer. The default action authorizer and requirement checkers deny every action. Empty requirements do not grant access. The apps have no registered executable actions.

`DeviceIdentity` references credentials indirectly. `DeviceTrustStore`, `DevicePairing`, `SessionAuthenticating` and `SecureStorage` define separate boundaries. Credential storage currently returns an unavailable error. `AuthenticatedSession` is an application value created by a trusted authenticator. A network payload claiming a sender, authentication result or session ID cannot produce verified identity on its own. Private proof bytes and user inputs are excluded from the logging API. OSLog records fixed operational events with configured thresholds. Presentation messages and wire errors use separate, stable categories and avoid passing underlying exception strings.

Future pairing must be user-confirmed and tied to the intended peer. The transport must use native TLS with peer trust verification. A versioned proof must bind identity to the active transport, negotiation and fresh challenge. Replay protection must check nonce freshness, request identity and session lifetime before actions become reachable. Credentials should live in a Keychain adapter with revocation and migration behavior. Execution must preserve action-level authorization, rate limits and explicit permissions.

Phase 02 ships interface boundaries, validation and deny-by-default behavior. TLS, pairing, proof validation, replay caches, Keychain persistence and OS automation remain future work.

## Phase 17 evidence

The [Security Center](../Security/SECURITY_CENTER.md) derives its data from existing stores and sessions. Read the [cross-platform threat model](../Security/THREAT_MODEL.md) and [remediation register](../Security/REMEDIATION_REGISTER.md) for the current verification boundary.
