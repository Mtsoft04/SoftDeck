# APK build

```sh
Scripts/build-android.sh all
Scripts/package-apk.sh debug
Scripts/package-apk.sh staging
Scripts/package-apk.sh release
```

Debug and Staging have separate package IDs and development signatures. Release is unsigned unless the signing environment is configured. The build emits one package per variant. ABI splits are outside this configuration. Packaging validates manifest metadata and applicable signatures.
