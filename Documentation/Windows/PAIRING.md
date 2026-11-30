# Windows pairing

Start Windows Agent, open Mobile connection and enable LAN on a private IPv4 interface. Select Pair device. Scan the 90-second QR from SoftDeck iOS or Android and approve on both screens when the six-digit codes match. A manually copied invitation can be used with port 8270.

Pairing combines certificate pinning, an invitation secret bound to the live TLS exporter and the signed identities of both devices. The invitation is single-use. Resource access applies only to items the Windows user shares locally. Revoke a phone from Mobile connection to disable subsequent requests. [Device identity](DEVICE_IDENTITY.md).
