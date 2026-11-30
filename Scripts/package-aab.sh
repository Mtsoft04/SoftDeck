#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
output="${SOFTDECK_ANDROID_OUTPUT:-$ROOT_DIR/Release/Android}"
artifact=SoftDeck-Android-v${SOFTDECK_VERSION}.aab
if ! android_release_signing_configured; then artifact="SoftDeck-Android-v$SOFTDECK_VERSION-unsigned.aab"; fi
input="$ROOT_DIR/Apps/SoftDeck-Android/app/build/outputs/bundle/release/app-release.aab"
"$ROOT_DIR/Scripts/verify-android-artifacts.sh" "$input" bundle
mkdir -p "$output"
cp "$input" "$output/$artifact"
cd "$output"
shopt -s nullglob
apks=(./*.apk)
shasum -a 256 ${apks[@]+"${apks[@]}"} "$artifact" > SHA256SUMS.txt
