# macOS DMG packaging

Run `Scripts/build-macos.sh universal Release`, then `Scripts/package-dmg.sh <app> <output> universal`. The compressed read-only DMG contains the integrated Agent and Studio, an Applications shortcut and installation instructions. The script verifies the image, mounts it read-only, checks the actual bundle and unmounts it.

Default builds use an ad-hoc app signature. Set `SOFTDECK_MACOS_DEVELOPER_ID` to an available Developer ID Application identity to request distribution signing. The script records no notarization claim. [Apple packaging](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution).
