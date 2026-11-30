# Encryption compatibility

The shared synthetic backup verifies HKDF-SHA256 purpose separation, AES-GCM combined nonce/ciphertext/tag and canonical associated data. C# rejects wrong keys, workspaces, modified revisions and oversized input. The fixture recovery bytes are deterministic test data.
