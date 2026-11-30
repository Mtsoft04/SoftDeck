# Network diagnostics

The iOS Devices screen provides a manual export of state, reconnect attempts, the last sanitized error code, and sampled application request and queue counters. It includes measured round-trip time when available. The Agent Devices screen reports the listener port, pending authentications, active sessions, and a surfaced error. Application logging uses OSLog with fixed messages and enumerated error codes. No export is uploaded automatically.

If discovery times out, confirm that Control Service is running and that both devices use the same local network. Check Local Network permission in System Settings or Settings. If identity verification fails, verify the certificate installed on the Agent and review the trusted device entry before re-pairing. A changed certificate requires a new verified trust flow.

Exports exclude endpoints, IP addresses, personal device names, keys, proofs, and payloads.
