# Profile import and export

A `.softdeckprofile` is a version-1 JSON file with profile metadata, portable appearance and default Deck settings, folder links and embedded Phase 09 Deck documents. The total file limit is 32 MiB, with at most 128 Decks and 128 Folders. Each embedded Deck and image is also checked against its own limits.

Import previews the new Profile and inserts a separate copy on confirmation. IDs are regenerated. Internal navigation is remapped. Other action configurations are stripped except for supported parameterless audio bindings. Rules, grants, Agent assignments and usage history are absent from the portable settings.
