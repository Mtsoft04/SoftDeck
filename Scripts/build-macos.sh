#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
architecture="${1:-universal}"
configuration="${2:-Release}"
case "$configuration" in Release|Staging|Debug) ;; *) exit 2 ;; esac
case "$architecture" in universal) archs='arm64 x86_64' ;; arm64|x86_64) archs="$architecture" ;; *) exit 2 ;; esac
require_xcode
output="$SOFTDECK_OUTPUT_DIR/Phase19/macOS-$architecture"
if [[ "$architecture" == universal ]]; then output="$SOFTDECK_OUTPUT_DIR/Phase19/macOS"; fi
signing=("CODE_SIGN_IDENTITY=-")
if [[ -n "${SOFTDECK_MACOS_DEVELOPER_ID:-}" ]]; then
    signing=(CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$SOFTDECK_MACOS_DEVELOPER_ID" ENABLE_HARDENED_RUNTIME=YES)
fi
xcodebuild -workspace SoftDeck.xcworkspace -scheme SoftDeck-macOS -configuration "$configuration" \
    -destination 'generic/platform=macOS' -derivedDataPath "$output" "ARCHS=$archs" ONLY_ACTIVE_ARCH=NO "${signing[@]}" build
"$ROOT_DIR/Scripts/verify-apple-bundle.sh" "$output/Build/Products/$configuration/SoftDeck Agent.app" macos "$architecture"
