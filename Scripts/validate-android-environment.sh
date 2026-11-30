#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_tool java "Install JDK 17–25 or set JAVA_HOME."
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
java -version
for item in platforms/android-36/android.jar build-tools/36.0.0/apksigner platform-tools/adb; do
    if [[ ! -f "$sdk/$item" ]]; then
        printf 'Missing Android SDK component %s in %s\n' "$item" "$sdk" >&2
        exit 1
    fi
done
printf 'SDK %s\n' "$sdk"
"$sdk/platform-tools/adb" version
if [[ -x "$sdk/emulator/emulator" ]]; then
    "$sdk/emulator/emulator" -list-avds
else
    printf 'Emulator is unavailable. Device tests require an ADB target.\n'
fi
df -h "$ROOT_DIR"
cd "$ROOT_DIR/Apps/SoftDeck-Android"
./gradlew --version
