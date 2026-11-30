# Security verification

Swift Testing covers bounds, strict message decoding, invitation expiry, transcript tampering, signature-purpose substitution, replay admission, host/global limits, failed persistence, explicit rejection, trust restoration, changed keys, missing local identity and revocation. Integration uses isolated in-memory storage and the existing bounded in-memory transport. The optional loopback TLS test imports a temporary PKCS#12 fixture in memory on macOS 15 and newer. It checks real TLS exporter agreement, mutual persistence and rejection of a wrong certificate pin. Fixtures are not shipped.

A production review should independently challenge certificate provisioning, the canonical transcript and exporter use, app signing/Keychain behavior, physical Local Network consent, background cancellation, and partial persistence. Formal cryptographic verification and large adversarial traffic tests are outside the current evidence.
