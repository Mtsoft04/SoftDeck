#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
"$ROOT_DIR/Scripts/test-apple.sh"
"$ROOT_DIR/Scripts/test-windows.sh"
