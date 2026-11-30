# Phase 07 network threat model

An attacker may publish a misleading DNS-SD service, open sockets, send malformed messages, replay captured messages or reconnect with a revoked key. DNS-SD names are routing hints. The phone verifies the exact Phase 06 certificate pin and application signing key. The Agent requires the peer key from its own Keychain and checks trust at authentication and each protected operation.

The WSS subprotocol and fresh TLS exporter separate this protocol from pairing. Role-specific signatures bind the session UUID, both identifiers, a fresh nonce, the exporter and protocol version. Transport readiness grants no access. Ordinary requests, subscriptions and snapshots require authenticated session context. The session UUID is routing data and grants no access on its own.

Only allowlisted read methods and change events are implemented. Application inventory and permission metadata require separate local Agent consent. Session count, connections, frame sizes, pending requests, output concurrency and message rate are bounded. Session revocation cancels the corresponding socket locally. A client disconnected from the Agent retains only an explicitly stale display cache.

Phase 06 still requires independent review and signed physical verification. Phase 07 networking is opt-in in Development and Staging and unavailable in Production. The app keeps the pairing and control listeners separate. No listener is started automatically. Remote actions are unavailable.
