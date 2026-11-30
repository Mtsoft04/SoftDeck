#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
case "${1:-all}" in
    debug) tasks=(:app:assembleDebug) ;;
    staging) tasks=(:app:assembleStaging) ;;
    release) tasks=(:app:assembleRelease) ;;
    bundle) tasks=(:app:bundleRelease) ;;
    all) tasks=(:app:assembleDebug :app:assembleStaging :app:assembleRelease :app:bundleRelease) ;;
    *) printf 'Usage: %s [debug|staging|release|bundle|all]\n' "$0" >&2; exit 2 ;;
esac
export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
cd "$ROOT_DIR/Apps/SoftDeck-Android"
./gradlew --no-daemon "${tasks[@]}"
