# Resource security

The network request carries only Agent ID, resource ID and launch mode. The macOS Agent uses the existing pinned TLS and session proof path, checks that the target is itself and verifies per-resource approval, the independent session grant, the running state and Emergency Stop. It checks trust again before the local dispatcher opens the registered target. Revocation or disconnect clears the session grant.

The router enforces correlation, request age, rate limits and replay protection. The dispatcher records an action type and sanitized outcome. Uncertain execution produces an error and is not automatically replayed. Published metadata omits URLs, local paths, arbitrary arguments and credentials.
