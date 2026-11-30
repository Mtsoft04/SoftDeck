#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
app="${1:?macOS APP required}"
out="${2:?output directory required}"
arch="${3:?architecture required}"
"$ROOT_DIR/Scripts/verify-apple-bundle.sh" "$app" macos "$arch"
mkdir -p "$out"
work="$(mktemp -d "$out/.dmg.XXXXXXXX")"
mounted=0
cleanup() {
    if [[ "$mounted" == 1 ]]; then hdiutil detach "$work/mount" || return; fi
    rm -rf "$work"
}
trap cleanup EXIT
mkdir "$work/stage" "$work/mount"
ditto "$app" "$work/stage/SoftDeck Agent.app"
ln -s /Applications "$work/stage/Applications"
cp Documentation/Release/INSTALLATION_GUIDE_EN.md "$work/stage/Installation.md"
cp Documentation/Release/INSTALLATION_GUIDE_VI.md "$work/stage/Cai-dat.md"
cp Documentation/Release/QUICK_START_GUIDE.md "$work/stage/QUICK_START_GUIDE.md"
name="SoftDeck-macOS-v$SOFTDECK_VERSION-$arch.dmg"
if [[ -n "${SOFTDECK_MACOS_DEVELOPER_ID:-}" ]]; then name="SoftDeck-macOS-v$SOFTDECK_VERSION-$arch-developer-id.dmg"; fi
hdiutil create -ov -volname "SoftDeck $SOFTDECK_VERSION" -srcfolder "$work/stage" -format UDZO -fs HFS+ "$work/$name"
hdiutil verify "$work/$name"
hdiutil attach -nobrowse -readonly -mountpoint "$work/mount" "$work/$name"
mounted=1
[[ -L "$work/mount/Applications" && -s "$work/mount/Installation.md" &&
   -s "$work/mount/Cai-dat.md" && -s "$work/mount/QUICK_START_GUIDE.md" ]]
"$ROOT_DIR/Scripts/verify-apple-bundle.sh" "$work/mount/SoftDeck Agent.app" macos "$arch"
hdiutil detach "$work/mount"
mounted=0
mv "$work/$name" "$out/$name"
