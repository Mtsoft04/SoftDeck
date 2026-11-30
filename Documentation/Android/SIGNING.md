# Signing

Debug and Staging use Android’s development key. Set all four environment variables for release signing.

- `SOFTDECK_ANDROID_KEYSTORE`
- `SOFTDECK_ANDROID_STORE_PASSWORD`
- `SOFTDECK_ANDROID_KEY_ALIAS`
- `SOFTDECK_ANDROID_KEY_PASSWORD`

Store key material and secrets outside version control. Preserve the package’s signing identity for future upgrades. With no credentials, the project outputs an unsigned Release APK and AAB.
