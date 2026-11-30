# macOS PKG packaging

Use `Scripts/package-pkg.sh <app> <output> <arch>`. The package targets Applications with a stable component identifier and no privileged scripts. Normal installation into Applications can prompt for administrator approval. The package contents are expanded and the enclosed app's architecture and signature are checked. User records live outside the payload. Set `SOFTDECK_MACOS_INSTALLER_ID` only for a provisioned Developer ID Installer certificate.
