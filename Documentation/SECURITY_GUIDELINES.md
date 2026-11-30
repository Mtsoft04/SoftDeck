# Security guidelines

Phase 01 has no network listener, connection client, credentials, OS automation or third-party packages. Running the Agent starts only its local lifecycle. The UI requests no network, Accessibility or automation permissions.

`AppLogger` uses the app bundle identifier as subsystem and records fixed OSLog events. It defines application, lifecycle, networking, security, storage, actions, device and performance categories. Keep credentials, tokens, user data and action payloads out of event text. Log thresholds are configured with `SOFTDECK_LOG_LEVEL`.

Place personal signing settings in an ignored local xcconfig. Store future credentials in Keychain Services behind `SecureStorage`. Keep provisioning artifacts and private keys outside version control. Use dedicated development identities for signed builds.

Before exposing any transport, document its trust boundaries, protocol versioning, peer verification, authorization rules and invalid-input handling. Action execution will need independent authorization before invoking any platform capability.
