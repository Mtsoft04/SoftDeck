# Persistence and migration

Phase 09 keeps Profile, Deck, Button, settings and images in one actor-isolated
SwiftData archive. It has no folder ownership, per-profile navigation or
application mapping records. A separate database would leave cross-record
operations without a shared transaction.

Phase 10 adds optional workspace records to the existing archive and preserves
the SwiftData schema and existing identifiers. Archives without workspace
records use empty metadata and the existing first-deck fallback. The library
validates the hierarchy and references before saving changes.
