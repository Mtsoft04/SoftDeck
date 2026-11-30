# Android App Bundle

```sh
Scripts/build-android.sh bundle
Scripts/package-aab.sh
```

The AAB contains the base manifest and bundle configuration. Android installs APKs. With a trusted release key, use official bundletool `build-apks` to generate a device-targeted set with `--connected-device`, or a universal APK set with `--mode=universal`. Use bundletool `install-apks` for the compatible set. The local build did not generate those sets. [Android bundletool](https://developer.android.com/tools/bundletool)
