# Security

Studio uses the existing macOS sandbox and a local SwiftData workspace. Preview never performs Actions. Files and network Deck transfers omit binding parameters and preserve neither permissions nor credentials. The LAN download requires the existing trusted WSS channel and a separate in-memory read grant. Display text and images may be sensitive and are shared only through an explicit publishing workflow. Pairing alone cannot download or edit configuration.
