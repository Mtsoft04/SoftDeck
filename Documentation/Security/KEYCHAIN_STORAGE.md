# Keychain storage

The existing SecureStorage protocol has a Security.framework adapter using the data protection Keychain. Identity and trust use separate versioned items and app-specific service namespaces. Items are WhenUnlockedThisDeviceOnly and synchronization is disabled. The application handles unavailable, missing, duplicate and inaccessible items with stable local errors. A missing private key with existing local trust never triggers automatic key replacement.

Trust pin and display metadata currently share one bounded Keychain record to commit locally with a single write. This avoids split-store disagreement during pairing and revocation. A future metadata cache must derive from the Keychain record. Physical signed-device tests are required to confirm provisioning and accessibility under deployment entitlements.
