# Cryptographic device identity

The Agent reuses the stable Phase 05 device ID, and iOS generates its own UUID when it first pairs. Each installation stores the ID, signing key, key format version and creation timestamp in its app-specific Keychain namespace. A changed display name updates the metadata signed on the next ceremony. The public identity includes platform, application version and P-256 public key. Pairing protocol version is agreed in the binding, independently of the version hints in Bonjour.

The local certificate used by the Mac for TLS is a separate provisioned key. The two application identities are signed over the TLS exporter, fresh Agent nonce and their role-specific message. The peer's P-256 fingerprint is computed from the 65-byte X9.63 representation using SHA-256. Hardware serials, MAC addresses and account identifiers are outside the identity format.
