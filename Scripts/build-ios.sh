#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
case "${1:-device}" in
    device) destination='generic/platform=iOS'; variant=iphoneos ;;
    simulator) destination='generic/platform=iOS Simulator'; variant=iphonesimulator ;;
    *) printf 'Usage: %s [device|simulator] [Release|Staging|Debug]\n' "$0" >&2; exit 2 ;;
esac
configuration="${2:-Release}"
case "$configuration" in Release|Staging|Debug) ;; *) exit 2 ;; esac
require_xcode
output="$SOFTDECK_OUTPUT_DIR/Phase19/iOS-$variant"
if [[ "$variant" == iphoneos ]]; then output="$SOFTDECK_OUTPUT_DIR/Phase19/iOS"; fi
xcodebuild -workspace SoftDeck.xcworkspace -scheme SoftDeck-iOS -configuration "$configuration" \
    -destination "$destination" -derivedDataPath "$output" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
"$ROOT_DIR/Scripts/verify-apple-bundle.sh" "$output/Build/Products/$configuration-$variant/SoftDeck.app" "$variant"
