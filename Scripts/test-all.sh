#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
"$ROOT_DIR/Scripts/quality-gate.sh"
"$ROOT_DIR/Scripts/test-regression.sh"
"$ROOT_DIR/Scripts/test-performance.sh"
