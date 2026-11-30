# Secure storage audit

The Apple Keychain adapter scopes credentials to the app and disables synchronization. Pairing identity records and trust snapshots are bounded. Debug UI test processes use injected isolated storage. Mac Developer builds need a provisioning profile authorizing the Keychain group. [Apple TN3137](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains).
