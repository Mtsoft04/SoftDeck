# Connection states

```mermaid
stateDiagram-v2
  [*] --> Disconnected
  Disconnected --> Discovering: Select trusted Agent
  Discovering --> Connecting: Matching service discovered
  Connecting --> Authenticating: WSS certificate verified
  Authenticating --> Synchronizing: Mutual proof verified
  Synchronizing --> Connected: Initial snapshot accepted
  Connected --> Disconnecting: User disconnect
  Disconnecting --> Disconnected: Close or deadline
  Connected --> Reconnecting: Retryable outage
  Reconnecting --> Discovering: Bounded backoff
  Authenticating --> Failed: Identity or proof failure
  Connected --> Revoked: Local trust withdrawn
  Failed --> Discovering: Explicit retry
```

Discovery, connection, authentication, and sync failures leave Connected unavailable. Temporary failures can retry when enabled. The app backgrounds directly to Disconnected. Attempt tokens prevent cancelled attempts from mutating later UI state. The state progression resides in the client orchestration and iOS observable model.
