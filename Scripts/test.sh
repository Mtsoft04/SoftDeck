#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

platform="${1:-all}"
case "$platform" in
    all|packages|ios|macos) ;;
    *) printf 'Usage: %s [all|packages|ios|macos]\n' "$0" >&2; exit 2 ;;
esac

if [[ "$platform" == all || "$platform" == packages ]]; then
    "$ROOT_DIR/Scripts/packages.sh" test
fi
if [[ "$platform" == ios || "$platform" == all ]]; then
    require_xcode
    destination="${SOFTDECK_IOS_DESTINATION:-}"
    if [[ -z "$destination" ]]; then
        destination="$(ios_destination)"
    fi
    xcodebuild -workspace SoftDeck.xcworkspace -scheme SoftDeck-iOS -configuration Debug \
        -destination "$destination" -derivedDataPath "$SOFTDECK_OUTPUT_DIR/SoftDeck-iOS" \
        -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test
fi
if [[ "$platform" == macos || "$platform" == all ]]; then
    require_xcode
    xcodebuild -workspace SoftDeck.xcworkspace -scheme SoftDeck-macOS -configuration Debug \
        -destination 'platform=macOS' -derivedDataPath "$SOFTDECK_OUTPUT_DIR/SoftDeck-macOS" \
        -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- test
fi
