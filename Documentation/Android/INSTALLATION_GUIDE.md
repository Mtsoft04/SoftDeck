# Installation guide

Use the signed Debug APK for Android 8 or newer. On a physical Android device, enable USB debugging and authorize the Mac when Android prompts. Confirm the correct target in `adb devices`.

```sh
adb install -r Release/Android/SoftDeck-Android-v0.18.0-debug.apk
adb shell am start -n com.softmanh.softdeck.debug/com.softmanh.softdeck.MainActivity
```

The package name for the Debug build is `com.softmanh.softdeck.debug`. Uninstalling it removes its local app data. Export an encrypted backup first if you need that workspace.
