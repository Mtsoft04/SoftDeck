# Windows device identity

The Agent generates a stable UUID and a P-256 signing key on first use of the Mobile connection screen. A separate P-256 key and self-signed leaf certificate protect TLS sessions. Private keys, peer public keys and revocations are stored under the current Windows user's DPAPI protection. The QR carries only the certificate fingerprint, address and expiring pairing invitation.

The phone stores the signed Agent identity and certificate pin. Changing either key requires new trust. Revocation is local and prevents the same phone identity from pairing or authenticating again. [Pairing workflow](PAIRING.md).
