# WebSocket architecture

Phase 07 opens a read-only communication channel in Development and Staging. Both application composition roots gate Production. The macOS operator starts each listener explicitly. The iOS app selects a Phase 06 trusted Agent. The network module owns wire framing, authentication, rate limits, routing, and synchronization. App models project connection state and supply sanitized local metadata.

```mermaid
flowchart LR
  IOS[iOS Devices and Dashboard] --> Client[ControlClient]
  Client -->|Pinned WSS and mutual proof| Server[ControlServer]
  Server --> Router[Per-session read-only router]
  Router --> Metadata[Agent status and consented metadata]
  Client --> Trust[Phase 06 trust store]
  Server --> Trust
```

See [server](WEBSOCKET_SERVER.md), [client](WEBSOCKET_CLIENT.md), [protocol reference](PROTOCOL_REFERENCE.md), and [security](../Security/COMMUNICATION_SECURITY.md).

Apple references for the native adapter include [WebSocket configuration](https://developer.apple.com/documentation/network/nwprotocolwebsocket) and [handshake metadata](https://developer.apple.com/documentation/network/nwprotocolwebsocket/metadata).
