# SoftDeck discovery and pairing

Phase 06 adds an explicit pairing window on macOS and foreground discovery on iOS. Discovery only locates possible endpoints. The private invitation from the intended Mac authenticates the TLS peer, the handshake verifies application signing keys, and local approvals establish persistent trust. Pairing records establish trust independently of the connection state.

```mermaid
flowchart LR
    Mac["Agent Devices"] --> Window["Time-limited pairing publisher"]
    Window --> Bonjour["DNS-SD hints"]
    Window --> Invite["Private QR or invitation text"]
    Bonjour --> Mobile["Mobile Add Device"]
    Invite --> Mobile
    Mobile --> TLS["TLS 1.3 with pinned Mac certificate"]
    Window --> TLS
    TLS --> Proofs["Exporter-bound identity proofs"]
    Proofs --> Approvals["Explicit confirmation on both devices"]
    Approvals --> Keychain["Local trust pins"]
```

- [Bonjour discovery](BONJOUR_DISCOVERY.md)
- [Network monitoring](NETWORK_MONITORING.md)
- [Pairing transport](PAIRING_TRANSPORT.md)
- [Pairing protocol](PAIRING_PROTOCOL.md)
- [Threat model](../Security/THREAT_MODEL.md)
- [Phase 06 report](../PHASE_06_REPORT.md)

Phase 07 uses that trust to authenticate a read-only control session. See the [WebSocket architecture](WEBSOCKET_ARCHITECTURE.md) and [Phase 07 report](../PHASE_07_REPORT.md).
