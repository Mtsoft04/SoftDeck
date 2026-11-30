# WebSocket server

The Agent opens an ephemeral TCP port after the operator enables Control Service in Devices. It advertises a separate `_softdeck-ws._tcp` Bonjour service. The service name includes a short deterministic digest of the Agent ID. TXT contains protocol and TLS markers. Neither field participates in trust decisions.

The listener is owned by a scoped task group. Stopping the service, stopping or restarting the Agent, or quitting cancels the listener and children. A connection has 8 seconds to open and 5 seconds to prove identity. The authenticated client limit is 1–5. A single device can occupy one authenticated slot. The configured listener port is displayed locally after readiness. An explicit client disconnect receives an acknowledgement and a close frame when possible. Revocation forces closure.
