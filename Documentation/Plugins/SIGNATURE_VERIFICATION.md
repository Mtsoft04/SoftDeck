# Signature verification

CryptoKit Ed25519 verifies the signature over the UTF-8 bytes of SoftDeckPlugin:Ed25519:v1, one null byte, the 32-byte public key and the exact canonical manifest bytes. The only manifest container is the version-1 envelope. The key fingerprint is lowercase SHA-256 hex of the raw public key. Approval is separate from cryptographic verification. Packages contain no private signing material.
