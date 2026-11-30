# Threat model

Current boundaries are local interactive input, standalone fixture readers and ZIP distribution. Validation rejects unsupported wire variants and oversized data. Backup metadata is authenticated by AEAD. The executable is unsigned, so distribution relies on obtaining artifacts and receipts through a trusted channel. Remote identity, replay protection and transport require a separate security review before a listener is enabled.
