#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

require_tool swiftlint "Run brew install swiftlint."
swiftlint lint --config .swiftlint.yml --no-cache
