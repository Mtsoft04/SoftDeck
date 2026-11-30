#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
output="${SOFTDECK_ANDROID_OUTPUT:-$ROOT_DIR/Release/Android}"
mkdir -p "$output"
case "${1:-debug}" in
    debug|staging) variant="${1:-debug}"; kind="$variant"; suffix="$variant"; native="$variant" ;;
    release)
        variant=release
        if android_release_signing_configured; then kind=signed-release; suffix=release; native=release
        else kind=unsigned-release; suffix=unsigned; native=release-unsigned; fi
        ;;
    *) printf 'Usage: %s [debug|staging|release]\n' "$0" >&2; exit 2 ;;
esac
source_apk="$ROOT_DIR/Apps/SoftDeck-Android/app/build/outputs/apk/$variant/app-$native.apk"
"$ROOT_DIR/Scripts/verify-android-artifacts.sh" "$source_apk" "$kind"
artifact="$output/SoftDeck-Android-v${SOFTDECK_VERSION}-$suffix.apk"
cp "$source_apk" "$artifact"
printf '%s\n' "$artifact"
