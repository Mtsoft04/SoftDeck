# Communication protocol

Phase 07 uses JSON application messages inside WSS with the subprotocol `softdeck-control.v1`. This session protocol uses identifiers and version types from SoftDeckModels. Phase 06 pairing retains a distinct network service and wire protocol. Exact version matching rejects incompatible frames before routing.

```mermaid
sequenceDiagram
  participant Phone as iPhone or iPad
  participant Agent as macOS Agent
  Phone->>Agent: WSS with pinned certificate
  Phone->>Agent: Hello with device ID
  Agent->>Phone: Fresh challenge and Agent signature
  Phone->>Agent: Phone signature
  Agent->>Phone: Signed acceptance of this channel
  Phone->>Agent: system.ping and events.subscribe
  Agent-->>Phone: Correlated acknowledgements
  Phone->>Agent: sync.snapshot
  Agent-->>Phone: Snapshot and current revision
  Agent-->>Phone: sync.updated with newer revision
```
