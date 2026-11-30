# Cryptographic key management

CryptoKit provides P-256 signing and verification, SHA-256 and HMAC-SHA256. Security.framework generates 32-byte random invitation secrets and challenge nonces. The software key fallback stores a private representation only inside the encrypted, device-only Keychain record. The app has no private-key export UI or transport. Secure Enclave backing and rotation certification are separate hardening work.

The TLS identity is read through SecIdentity. Its private key is used by Network.framework, and the Agent never serializes it. The full certificate digest is supplied out of band. The displayed six-digit value is a comparison aid within that already pinned session. It is not accepted as a PIN, encryption key or reusable credential.
