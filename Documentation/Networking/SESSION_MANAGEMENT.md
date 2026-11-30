# Session management

A server-chosen random session ID is bound to the proof transcript and the verified peer. The registry tracks pending sockets and authenticated clients separately. The device's local alias is for UI display only. Disconnect closes a single session while preserving trust. Revoking or forgetting a trusted device updates the trust store and closes its active session. Every new connection reauthenticates and obtains a new session ID. Protected requests, periodic checks, and events consult current trust.

Revocation is enforced on the device where it is performed. When the Agent revokes a remote peer, the mobile app may observe a generic transport close and make bounded attempts with its locally saved entry. The Agent rejects every such attempt.
