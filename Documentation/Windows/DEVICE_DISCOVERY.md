# Windows device discovery

The Agent listens on a private IPv4 interface selected in Mobile connection. Scan the QR to obtain the pairing address, or enter the address and port 8270 manually. Use port 8271 for Control v1. Mobile remembers the Windows control address by Agent identity. If that address changes, use Connect by address on Android or save the new IPv4 address in the iOS paired-device settings.

Windows DNS-SD advertisement remains pending. Mobile validates the pinned certificate and trusted Agent key regardless of how it obtained the address. [Windows LAN control](WEBSOCKET_SERVER.md).
