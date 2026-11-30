# Android Packaging

Run `Scripts/build-android.sh all` and the existing APK/AAB packaging commands, or use `Scripts/build-all.sh --platform android`. Release uses R8 and resource shrinking. Builds cover the actual runtime ABIs reported by aapt and the bundle inventory. Use the signed Debug APK to validate a physical device where no release identity is configured.

Run `java -jar bundletool.jar validate --bundle=<bundle>` against the AAB. Use `bundletool build-apks --bundle=<bundle> --output=<output.apks> --mode=universal` with the intended signing identity for a universal APK set. Omit the mode for ABI-targeted splits, or add `--connected-device` when building for a connected test device. Use `bundletool install-apks --apks=<output.apks>` on an authorized handset. [Google bundletool](https://developer.android.com/tools/bundletool).
