# Troubleshooting

If Gradle cannot find the SDK, set `ANDROID_HOME` and rerun the validator. If ADB reports unauthorized, unlock the test device and accept its USB debugging prompt. If package installation reports a signing mismatch, check the package’s existing signing identity before making changes that could remove local data. For Espresso failures on Android 17, use an API 36 device or select the accessibility smoke test directly. A discovered SoftDeck name does not imply an available control session.
