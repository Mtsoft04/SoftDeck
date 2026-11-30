#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
cd "$ROOT_DIR/Apps/SoftDeck-Android"
case "${1:-}" in
    "") ./gradlew --no-daemon :core:test :app:lintDebug ;;
    --device)
        count=$("$ANDROID_HOME/platform-tools/adb" devices | awk '$2 == "device" { n++ } END { print n+0 }')
        [[ "$count" == 1 ]] || { printf 'Connect exactly one Android test target.\n' >&2; exit 1; }
        ./gradlew --no-daemon :app:connectedDebugAndroidTest
        ;;
    *) printf 'Usage: %s [--device]\n' "$0" >&2; exit 2 ;;
esac
