# Message routing

A per-session actor validates the matching session and message ID, then checks the method against an allowlist. Known operations yield typed replies. An unknown method returns `methodNotSupported`. A denied metadata query returns `unauthorized`. Malformed input, stale session IDs, repeated request IDs, and unsupported versions close the session. Trust is checked around each routed request and event.

The router exposes version, Agent name and status, session, inventory pages, permission status, capabilities, synchronized snapshots and events. Any action execution or cancellation method is unavailable.
