# Development setup

Open `Apps/SoftDeck-Android` in Android Studio. Set `ANDROID_HOME` when the SDK lives outside the default macOS path. Install JDK 17–25, Android SDK Platform 36, Build Tools 36.0.0, platform-tools and an Android 16/API 36 emulator image for Compose tests. The repository wrapper selects Gradle 9.2.0.

```sh
Scripts/validate-android-environment.sh
Scripts/test-android.sh
Scripts/build-android.sh all
```

Android 8/API 26 is the minimum install target. Use a development emulator or spare Android device for test data.
