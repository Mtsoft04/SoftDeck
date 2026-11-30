# Dependencies

See `Apps/SoftDeck-Android/gradle/libs.versions.toml` for pinned direct versions. The build uses Gradle 9.2.0, AGP 9.0.1, Kotlin 2.2.10, KSP 2.3.10, Compose BOM 2025.10.01, Room 2.8.3 and Navigation 2.9.5. Gradle resolves from Google Maven, Maven Central and the Gradle Plugin Portal. Checksum verification detects changes to the pinned dependency bytes. CVE review and checksum verification are independent checks.

Pairing uses Conscrypt 2.10.0 for the TLS 1.3 exporter and OkHttp 5.4.0 for WSS. QR scanning uses CameraX 1.5.3 and the bundled ML Kit barcode model 17.3.0. [Conscrypt exporter API](https://github.com/google/conscrypt/blob/master/common/src/main/java/org/conscrypt/Conscrypt.java) · [CameraX releases](https://developer.android.com/jetpack/androidx/releases/camera) · [ML Kit QR scanning](https://developers.google.com/ml-kit/vision/barcode-scanning/android).

```sh
cd Apps/SoftDeck-Android
./gradlew --dependency-verification strict :app:dependencies --configuration debugRuntimeClasspath
./gradlew --dependency-verification strict :app:writeReleaseRuntimeCoordinates
../../Scripts/audit-android-dependencies.sh --runtime
../../Scripts/audit-android-dependencies.sh
```

The runtime audit queries only the selected Release runtime graph. The full audit queries all coordinates pinned in verification metadata, including build and test tools. Both send public dependency names and versions to OSV. [OSV batched queries](https://google.github.io/osv.dev/post-v1-querybatch/)
