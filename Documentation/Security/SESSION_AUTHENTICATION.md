# Session authentication

The iOS client verifies the SHA-256 pin of the leaf certificate from its Phase 06 trust entry. TLS requires 1.3 or later and disables resumption. The WSS session uses a distinct TLS exporter label. The peers sign fresh transcript material with the stored P-256 identity. The transcript binds both peer UUIDs, the random server nonce, the server-selected session UUID and the TLS exporter. Separate purpose tags distinguish Server Challenge, Phone Proof and Server Acceptance. A proof from another TLS channel or another role fails verification. Server acceptance is checked by the client before application data is used.

The Agent uses the installed Phase 06 Keychain identity. The session never sends a private key, pairing code, TLS exporter, or credential. Explicit revocation deny access and invalidate active sessions.
