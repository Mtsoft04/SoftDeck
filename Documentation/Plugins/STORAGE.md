# Plugin storage

SwiftData extends the existing V1 archive with an optional plugin section. It records installations, identity floors, publisher public keys, grants, a namespaced nonnegative Int64 counter and bounded history. The read and write APIs accept only a validated invocation for that plugin and operation. Uninstall removes its counter. The SDK includes no unrestricted file APIs or State data access.

The archive allows up to 48 installed plugins, 48 trusted or revoked publisher entries and 256 retained plugin identities. It keeps the newest 200 activity records. Each installation keeps at most one previous release for rollback. Request previews are recorded as plugin activity, while actual HTTP and AI outcomes remain in the Phase 12 integration history.
