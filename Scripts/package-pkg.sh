#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
app="${1:?macOS APP required}"
out="${2:?output directory required}"
arch="${3:?architecture required}"
"$ROOT_DIR/Scripts/verify-apple-bundle.sh" "$app" macos "$arch"
mkdir -p "$out"
work="$(mktemp -d "$out/.pkg.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
name="SoftDeck-macOS-v$SOFTDECK_VERSION-$arch.pkg"
if [[ -n "${SOFTDECK_MACOS_INSTALLER_ID:-}" ]]; then name="SoftDeck-macOS-v$SOFTDECK_VERSION-$arch-developer-id.pkg"; fi
pkgbuild --component "$app" --install-location /Applications --identifier com.softmanh.softdeck.agent.pkg \
    --version "$SOFTDECK_VERSION" "$work/component.pkg"
sign=()
if [[ -n "${SOFTDECK_MACOS_INSTALLER_ID:-}" ]]; then
    sign=(--sign "$SOFTDECK_MACOS_INSTALLER_ID")
fi
productbuild --package "$work/component.pkg" ${sign[@]+"${sign[@]}"} "$work/$name"
pkgutil --expand-full "$work/$name" "$work/expanded"
base="$(find "$work/expanded" -name 'SoftDeck Agent.app' -type d -print -quit)"
[[ -n "$base" ]]
"$ROOT_DIR/Scripts/verify-apple-bundle.sh" "$base" macos "$arch"
if [[ -n "${SOFTDECK_MACOS_INSTALLER_ID:-}" ]]; then pkgutil --check-signature "$work/$name"; fi
mv "$work/$name" "$out/$name"
