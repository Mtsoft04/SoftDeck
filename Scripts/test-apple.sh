#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
"$ROOT_DIR/Scripts/packages.sh" verify
"$ROOT_DIR/Scripts/build.sh" all
"$ROOT_DIR/Scripts/test.sh" ios
"$ROOT_DIR/Scripts/test.sh" macos
