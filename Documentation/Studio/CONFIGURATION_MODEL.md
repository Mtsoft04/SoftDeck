# Configuration model

Studio uses existing Profile, Deck, DeckButton, Folder, MacroDefinition and IntegrationDefinition types. Its Deck record carries the full validated local document and an authoritative integer sequence. The existing V1 archive adds one optional ledger. Data from prior versions loads with an empty ledger. Keychain, live sessions, effective grants and histories from other features remain outside portable Deck data.
