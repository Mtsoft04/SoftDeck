# Authentication

REST and webhooks support no authentication, bearer, X-API-Key and Basic over HTTPS. Basic expects username and password in the secure field, separated by a colon. The AI adapter controls its own credential header. A credential reference resolves only when the approved origin matches the actual destination. Providers determine account access, key scopes and model entitlements.
