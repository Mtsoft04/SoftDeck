# Bonjour discovery

Mac pairing registers `_softdeck._tcp` in `local.` on a dynamic port. Each window uses an ephemeral non-personal label. TXT exposes protocol, platform, app version and availability hints. It never includes a stable device identifier, proof, TLS pin or bearer invitation.

```mermaid
flowchart LR
    Start["Add Device → Find Nearby Agents"] --> Browse["NWBrowser"]
    Browse --> Results["Bounded, deduplicated results"]
    Results --> Pick["Optional unverified selection"]
    Invite["QR or pasted invitation"] --> Verified["Pinned TLS client"]
    Pick --> Verified
```

SwiftUI owns the browse task. A cancellation stops the browser. At most 32 sorted service names are shown and deduplicated within the fixed type and domain. Lost services disappear when Network.framework replaces the snapshot. Selection filters the invitation service name, and the complete TLS certificate pin remains the source of verified identity. Manual endpoints accept local IPv4, IPv6, single-label names and .local hostnames with ports 1–65535. Native resolution and IPv6 scope handling depend on the active interface.

The iOS and Mac Info.plist use the same registered service type. Neither target adds a raw multicast entitlement. The OS owns the permission decision and the app maps Bonjour policy-denied to unavailable. Actual privacy consent must be checked on physical devices. [Apple local-network privacy documentation](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)
