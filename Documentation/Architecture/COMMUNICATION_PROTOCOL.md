# Communication protocol

The transport-independent codec implements JSON protocol 1.0. An envelope is a JSON object with `version` ({major, minor}), `id`, optional `correlationID`, `type`, `timestamp` (Unix milliseconds), `senderID` and a typed `payload`. Identifiers encode as UUID strings. Reply and error types require correlation. A correlation ID cannot refer to its own envelope.

The message families cover handshake (hello, welcome, disconnect), heartbeat (ping, pong), authentication (challenge, response, result), device (information, capabilities, status), action (request, result, cancellation), synchronization (snapshot request and response, configuration update, acknowledgement) and typed errors. The three error payloads carry bounded, non-sensitive information. Version negotiation selects the highest explicitly offered supported version with the same major version and a minor version at most the local minor. A welcome's selected version must equal the envelope version. An unsupported version or unknown discriminator returns a typed local error. A future session layer can map it to an appropriate reply when safe.

`ProtocolCodec` is the boundary for encoding and decoding. It checks the 65,536-byte frame limit, supported version, known discriminator and payload constraints. Constraints include bounded timestamp, bounded challenge and proof bytes, correct authentication result shape, bounded device information, validated action versions and structured result. The test bundle contains hello and action request fixtures and tests every message discriminator. Decoded sender IDs and authentication result DTOs convey claims. Establishing trust requires a separate authenticator.

`InMemoryTransport.pair` provides two cancellable endpoints, bounded FIFO queues and observable transport state with no real sockets. Both ends connect before sending. Disconnect closes both ends, clears queued messages and resumes pending receivers. There is one pending receive per endpoint, and cancellation unregisters that receive if the handoff has not occurred. A frame already handed to the receiver is delivered. Transport state reports local byte-layer readiness. Application-connected means authenticated.

```mermaid
stateDiagram-v2
    [*] --> Disconnected
    Disconnected --> Discovering: begin discovery
    Disconnected --> Connecting: connect
    Discovering --> Connecting: connect
    Connecting --> Authenticating: transport open
    Authenticating --> Connected: verified session
    Connected --> Reconnecting: transport lost
    Connecting --> Reconnecting: recoverable failure
    Authenticating --> Reconnecting: timeout with retry budget
    Reconnecting --> Connecting: backoff completes
    Connecting --> Failed: terminal failure
    Authenticating --> Failed: rejected or exhausted
    Reconnecting --> Failed: exhausted
    Failed --> Discovering: explicit retry
    Failed --> Connecting: explicit retry
    Discovering --> Disconnecting: disconnect
    Connecting --> Disconnecting: cancel
    Authenticating --> Disconnecting: cancel
    Reconnecting --> Disconnecting: cancel
    Connected --> Disconnecting: disconnect
    Failed --> Disconnecting: disconnect
    Disconnecting --> Disconnected: transport closed
```

`ConnectionCoordinator` serializes operations and rejects invalid transitions. The task that owns connect or reconnect cancels it. Timeouts race each open/authentication stage against injected monotonic timing inside a task group. Adapters cooperate with task cancellation so the group can return after a timeout. Retry uses bounded exponential backoff capped by policy. A rejection is terminal. The offline roots disable retries and have no way to establish a session. There is no live heartbeat, reconnect scheduler or network listener.

## Future communication sequence

```mermaid
sequenceDiagram
    participant C as Controller
    participant A as Agent
    C->>A: Open native TLS transport
    C->>A: Hello with supported versions
    A-->>C: Welcome with selected version
    A->>C: Authentication challenge
    C->>A: Proof bound to channel and challenge
    A-->>C: Authentication result
    Note over A: Future session verifies replay, permissions and capabilities
    C->>A: Correlated request
    A-->>C: Typed result
```

This sequence is a design for a later transport. Phase 02 implements the contracts, validation and local coordinator tests.
