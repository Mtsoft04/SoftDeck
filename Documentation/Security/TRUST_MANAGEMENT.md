# Trust management

Each peer record contains the verified ID and public key, fingerprint derived from that key, pairing time, local display name, platform, application version, key format version, status and change time. Mobile additionally pins the Agent TLS certificate. User renaming changes local metadata only. Discovery never writes records.

The bounded repository checks stable ID, key and TLS pin before any write. A collision or changed pin requires local review, revocation or forget, and explicit permission to pair again. An exact retry still requires fresh signed approval from both ends. Successful trust storage cannot imply an authenticated Phase 07 connection. Credentials and active endpoints remain separate.
