# Security boundaries

The Agent remains local and starts no listener. Action requests go through the shared registry configured with explicit deny authorization and no live handlers. The connection service only reports disconnected and rejects network operations. Trust, future credential storage and OS permissions are separate concerns. Permission API checks make no change to TCC.

```mermaid
sequenceDiagram
    participant Peer
    participant Session
    participant Auth as Authorization
    participant Registry
    participant Handler
    Peer->>Session: Typed request
    Session->>Auth: Verified session and device
    Auth->>Registry: Authorized action
    Registry->>Registry: Capability, OS permissions and schema validation
    Registry->>Handler: Future approved handler
    Handler-->>Peer: Structured result
    Note over Session,Handler: Future path only. Phase 05 rejects at authorization.
```

The native bundle retains the existing entitlement and signing configuration. The privacy manifest declares app-local UserDefaults access with CA92.1 and no tracking or collection. No screen data or input is captured. [Apple required reason APIs](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest)
