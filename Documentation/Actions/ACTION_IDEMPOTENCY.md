# Action idempotency

The dispatcher rejects the same request ID while queued, running, or within the last 128 admissions. The ID window is process-local. Persisted history is for observation, separate from admission. There is no replay or automated retry across restart. Per-device fingerprints and reconnect replay semantics require an authenticated action protocol.
