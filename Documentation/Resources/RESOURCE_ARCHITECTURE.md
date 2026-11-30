# Resource architecture

Studio approves a local locator and assigns a stable resource ID. A Deck binds that ID to an owning Agent and a launch mode through the existing Action Binding format. The mobile client selects the alternative for its current authenticated Agent and sends the binding over Control v1. On macOS the existing local dispatcher checks session and resource permissions and uses the system workspace to perform the operation.

The Windows Agent has a local Resource Library with its own stable local IDs and the Windows Shell adapter. Windows resource addresses remain in its local registry. Windows also serves locally shared resource summaries and typed launch requests over authenticated Control v1. Pairing and control share a pinned Agent certificate and use separate TLS exporter labels.

See [registry](RESOURCE_REGISTRY.md), [binding](RESOURCE_BINDING.md), [security](RESOURCE_SECURITY.md) and [phase status](../PHASE_18_11_REPORT.md).
