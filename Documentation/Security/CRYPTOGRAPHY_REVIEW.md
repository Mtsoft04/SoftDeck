# Cryptography review

Apple uses CryptoKit P-256 for signing and distinct role transcripts. The encrypted backup uses HKDF-SHA256 and AES-GCM with schema, purpose, identity and revision in associated data. C# verifies an offline backup fixture. Production key rotation and recovery ceremony are open.
