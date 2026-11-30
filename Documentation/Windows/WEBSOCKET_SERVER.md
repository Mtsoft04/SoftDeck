# Windows LAN control

Windows Agent 0.18.11 exposes two opt-in listeners on the selected private IPv4 interface. Port 8270 handles pairing and port 8271 handles WebSocket Control v1. The QR includes the private address and a single-use invitation valid for 90 seconds. Users compare the six-digit code and approve the phone at both ends. The Agent stores the device keys, trusted phone records and revocations using Windows DPAPI for the current Windows user. [DPAPI ProtectedData](https://learn.microsoft.com/en-us/dotnet/api/system.security.cryptography.protecteddata).

The listeners use Bouncy Castle TLS 1.3 with separate ALPN identifiers for pairing and control. Mobile pins the leaf certificate from the invitation. Each protocol signs a transcript bound to the exporter from that TLS connection. The WSS upgrade selects the existing SoftDeck subprotocol before handing off framing to .NET. [Bouncy Castle](https://www.nuget.org/packages/BouncyCastle.Cryptography/2.7.0) · [.NET WebSocket framing](https://learn.microsoft.com/en-us/dotnet/api/system.net.websockets.websocket.createfromstream?view=net-10.0).

The Windows Agent supports resource catalog, open requests and retrieval of the explicitly published Deck. It verifies the selected Agent ID, resource ID, mode, request window and trusted key before dispatch. Stop and Emergency Stop close listeners and sessions. Revoking an individual phone blocks its next request and future sessions. A fresh LAN start after Stop or Emergency Stop requires local interaction.

Windows currently uses its QR address or a manually entered address. DNS-SD advertising, resource event delivery and general remote actions remain pending on Windows. The app uses the existing Windows Firewall rules.
