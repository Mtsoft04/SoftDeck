#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_xcode
"$ROOT_DIR/Scripts/scan-secrets.sh"
for package in SoftDeckSecurity SoftDeckNetworking SoftDeckActions SoftDeckCloud SoftDeckStorage; do
    swift test --package-path "$ROOT_DIR/Packages/$package"
done
