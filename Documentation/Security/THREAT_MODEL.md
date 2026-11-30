# SoftDeck Phase 06 threat model

Pairing assumes the user can read the intended Mac's local display and deliberately share a fresh invitation with their phone. Neither Bonjour nor manually entered network addresses are trust evidence. A Mac needs an explicitly selected local TLS identity. The mobile client authenticates its certificate by the complete SHA-256 digest transferred out of band. The Agent requires a short-lived, single-use invitation and local approval. Users should regenerate an invitation if anyone else could have seen it.

| Threat | Control |
| --- | --- |
| Forged Bonjour data and endpoint substitution | TXT and service names are hints. A network endpoint alone cannot start authenticated pairing. An invitation supplied out of band pins the exact TLS certificate. |
| Active interception | TLS 1.3 and exact certificate pinning. Directional P-256 proofs bind both peer identities to a TLS exporter, invitation ID and fresh challenge. |
| Pairing attempts and replay | A 256-bit random invitation is consumed after a valid identity proof. The MAC/approval transcript is bound to the same channel and never accepted in another session. |
| Impersonation or reinstall | A stable local ID and signing key live together in Keychain. A changed key for a known ID or a reused key for a different ID yields an identity conflict. |
| Lost device or revoked peer | A local Keychain tombstone denies authorization immediately. Re-pairing after revocation requires an explicit local reset of the matching record and a fresh approved ceremony. |
| Resource exhaustion | Admission limits, message bounds before body read, attempt budget, an expiring pairing window and a connection deadline. An attacker can still cause temporary denial of service. |
| Metadata exposure | No identity material or invite secret in Bonjour. No secrets, endpoints or verification strings in logs. |
| Downgrade | TLS minimum 1.3, private ALPN, exact pairing protocol version, no plaintext retry. |
| Partial completion | Both participants confirm the authenticated transcript before writes. One side can retain a verified trust pin if the final acknowledgement is lost. A trust pin carries no active session or action permissions. Retry requires a new invitation and both approvals. |

A compromised or malicious device with access to the Mac's display or Keychain falls outside this trust model. A verification code by itself is not an authentication method. Direct physical tests and independent review of the channel binding, trust persistence and lifecycle are release gates.

## Phase 17 cross-platform boundaries

```mermaid
flowchart LR
    Mobile["iPhone / iPad"] -->|"TLS pin + role proof"| Mac["macOS Agent"]
    Mac -->|"Live, scoped grant"| Effect["Local audio / Studio read"]
    Mobile -->|"User-reviewed HTTPS"| Provider["HTTP / AI provider"]
    Mobile -->|"Authenticated ciphertext"| Cloud["Supabase"]
    Windows["Windows trial"] -->|"Local controls"| WindowsAudio["Core Audio"]
```

| Asset or boundary | Threat | Current control and residual gap |
| --- | --- | --- |
| Paired device identity | Impersonation, stale trust, lost private key | Pinned TLS, signed role-bound challenge and local revocation. Current physical handshake and revocation remain release checks |
| Local effects | A trusted device exceeds its authorization | Dedicated session grants and local emergency stop. Windows effects are local only |
| Workspace backup | Tampering, cross-account read, key disclosure | AES-GCM authenticated metadata, scope-separated HKDF and owner checks. Hosted RLS and supervised recovery remain open |
| HTTP and AI | Wrong destination, abusive response, or excessive usage | HTTPS, credential origin and bounded output. DNS preflight does not enforce the transport peer |
| Plugins and portable files | Untrusted configuration grants effects or consumes resources | Declarative validation, permissions and bounds. Full adversarial parser and native UI testing remain open |
| Build and distribution | Changed dependency, unsigned artifact or mistaken architecture | Pinned CI actions and PE/checksum checks. Provenance, signing and clean runtime machines remain open |

The local OS, framework trust stores and interactive accounts are part of the platform trust base. A compromised OS administrator and an unauthorized upstream provider need separate controls.
