# HTTP API security

HTTPS and a lexical host policy apply to custom requests. The HTTP adapter uses ephemeral sessions, blocks redirects and caps output. Credential resolution is scoped to the configured origin. DNS preflight does not enforce the actual socket peer. [Findings](SECURITY_FINDINGS.md).
