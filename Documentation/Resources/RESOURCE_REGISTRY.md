# Resource registry

macOS stores a schema 1 registry in the Agent's local preferences. A record contains UUID, Agent ID, kind, title, local locator, file identity, sharing policy and timestamps. Windows stores a schema 1 registry in the user's application-data directory. Its records include local paths, hashes for approved executables and timestamps. Both lists are bounded to 128 entries.

Registering the same unchanged locator reuses the existing ID. Relinking preserves the ID and display name. macOS clears the item's remote approval after relinking. An invalid registry is surfaced as an error. Registry contents are omitted from portable SoftDeck archives.
