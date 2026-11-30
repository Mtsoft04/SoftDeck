# Pairing protocol v1

The only application protocol allowed on the pairing listener is `softdeck-pairing/1`. It uses TLS 1.3 with a pinned Mac leaf certificate and a four-byte unsigned big-endian length before each UTF-8 JSON message. The receiver reads exactly the prefix and declared payload. Payloads must be 1–4096 bytes. An invitation is bounded to 2048 bytes.

The invitation contains version 1, a random UUID, a 256-bit secret, the complete SHA-256 TLS leaf digest, an expiration time and DNS-SD service name. The Mac may regenerate it by stopping the old window. Endpoint selection can come from Bonjour or an explicitly entered address. The endpoint cannot replace the pin. Agent-enforced deadlines and single-use state control validity independently of the phone's wall clock.

| Direction | Message | Validation |
| --- | --- | --- |
| Mobile → Mac | Hello | Exact version, invitation ID and HMAC over the TLS exporter, mobile P-256 public identity |
| Mac → Mobile | Challenge | Fresh 32-byte nonce, Mac P-256 public identity and Mac proof |
| Mobile → Mac | Proof | Mobile signature over the same authenticated transcript |
| Mac → Mobile | Approval | Mac signature indicating explicit local approval, or typed rejection |
| Mobile → Mac | Confirmation | Mobile signature, sent only after explicit mobile confirmation |
| Mac → Mobile | Acknowledgement | Mac signature, sent only after local trust persistence succeeds |
| Mobile → Mac | Receipt | Mobile signature confirming its own persistence |

Proofs use ECDSA P-256 with SHA-256. The canonical transcript is a fixed domain tag followed by length-prefixed version (one byte), invitation UUID in lowercase ASCII, exporter, challenge, and mobile and Mac identity fields. Identity fields are lowercase UUID, NFC UTF-8 display name, platform string, ASCII application version, one byte for key version 1 and ANSI X9.63 P-256 public key. Role and purpose prefixes distinguish each signature. The exporter is 32 bytes from the TLS session with label `EXPORTER-SoftDeck-Pairing-v1`. Malformed, expired, replayed, unexpected and unsupported messages close the connection. No remote action is accepted.

The visible six-digit value is a channel comparison aid derived from the authenticated transcript. Users still rely on the complete out-of-band certificate pin and both local confirmations. This is neither a password exchange nor a standalone short authentication string protocol.
