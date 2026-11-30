# Persistence and migration

The existing SwiftData V1 schema and JSON archive version remain in use. The archive adds an optional image dictionary and reads legacy archives that omit it. Save compares the entire expected saved snapshot to the current document before atomically applying deck metadata, cells, bindings and images. Failure rolls back changes. Import or duplication can insert and activate a fresh deck in a single commit.
