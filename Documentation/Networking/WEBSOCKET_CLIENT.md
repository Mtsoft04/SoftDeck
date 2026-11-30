# WebSocket client

The Devices screen allows choosing a paired Agent, checking state, retrying, disconnecting, and exporting sanitized diagnostics. The app remembers the selected Agent UUID and revalidates it against Keychain-backed trust. Successful TLS negotiation, mutual session authentication, a system ping, event subscription, and initial snapshot are required before the dashboard presents Connected.

The client closes its socket when the app enters the background. The optional connect-on-launch preference also handles foreground reentry with a fresh trust check and full snapshot. Manual disconnect stops automatic connection for that process until a new manual connection. Automatic reconnect defaults off and is bounded per attempt sequence.
