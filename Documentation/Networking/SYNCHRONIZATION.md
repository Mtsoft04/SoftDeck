# Synchronization

Session bootstrap obtains a complete bounded summary containing Agent name, app version, lifecycle, capability catalog, and optional permitted metadata. Inventory uses separate pages. The server checks the summary periodically and emits a revision only when the snapshot changes. Each event replaces the bounded summary. It does not carry application-list diffs. Revisions are monotonic within a session. Gap recovery asks for a fresh snapshot.

The iOS cache is process-local and keyed by trusted Agent. Disconnected views call out that cached data may be stale. Revocation clears the affected cache. No payload is sent to a cloud backend.

Phase 10 adds an optional foreground application bundle ID to an authenticated revision when its Mac session grant is enabled. The mobile client retains it only in active session memory. [Protocol and compatibility](../Profiles/APPLICATION_CONTEXT_PROTOCOL.md)
