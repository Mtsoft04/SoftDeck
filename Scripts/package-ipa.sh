#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
app="${1:?unsigned iphoneos APP required}"
out="${2:?output directory required}"
"$ROOT_DIR/Scripts/verify-apple-bundle.sh" "$app" iphoneos
mkdir -p "$out"
work="$(mktemp -d "$out/.ipa.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir "$work/Payload"
ditto "$app" "$work/Payload/SoftDeck.app"
archive="SoftDeck-iOS-v$SOFTDECK_VERSION-unsigned.ipa"
ditto -c -k --keepParent "$work/Payload" "$work/$archive"
unzip -tq "$work/$archive"
ditto -x -k "$work/$archive" "$work/check"
"$ROOT_DIR/Scripts/verify-apple-bundle.sh" "$work/check/Payload/SoftDeck.app" iphoneos
mv "$work/$archive" "$out/$archive"
