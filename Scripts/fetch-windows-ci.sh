#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
[[ $# == 5 ]] || { printf 'Usage: %s OWNER/REPO RUN_ID EXPECTED_COMMIT VERSION NEW_OUTPUT_DIRECTORY\n' "$0" >&2; exit 2; }
repo="$1"; run="$2"; expected="$3"; version="$4"; output="$5"
[[ "$repo" =~ ^[[:alnum:]_.-]+/[[:alnum:]_.-]+$ && "$run" =~ ^[0-9]+$ &&
   "$expected" =~ ^[0-9a-f]{40}$ && "$version" == "$SOFTDECK_VERSION" ]] || exit 2
require_tool gh 'Install GitHub CLI and authenticate for the authorized repository.'
[[ ! -e "$output" ]] || { printf 'Output already exists.\n' >&2; exit 1; }
information="$(gh run view "$run" --repo "$repo" --json headSha,conclusion,workflowName,event)"
python3 -c 'import json,sys
run=json.loads(sys.argv[1])
if (run["headSha"],run["conclusion"],run["workflowName"],run["event"]) != (
    sys.argv[2],"success","SoftDeck Windows build","workflow_dispatch"):
    raise SystemExit("Workflow, source commit or conclusion mismatch.")' "$information" "$expected"
mkdir -p "$(dirname "$output")"
work="$(mktemp -d "$(dirname "$output")/.windows-ci.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
for arch in x64 arm64; do
    gh run download "$run" --repo "$repo" --name "softdeck-windows-$version-$arch-setup" --dir "$work/$arch"
    python3 - "$work/$arch" "$expected" "$version" "$arch" <<'PY'
import hashlib
import json
from pathlib import Path
import sys
import struct

folder = Path(sys.argv[1])
commit, version, arch = sys.argv[2:]
name = f"SoftDeck-Windows-v{version}-{arch}-Setup.exe"
identity = json.loads((folder / "build-identity.json").read_text(encoding="utf-8-sig"))
if (identity["sourceCommit"], identity["version"], identity["architecture"], identity["artifact"]) != (
    commit, version, arch, name
):
    raise SystemExit("Installer build identity mismatch.")
with (folder / name).open("rb") as artifact:
    header = artifact.read(64)
    if len(header) != 64 or header[:2] != b"MZ":
        raise SystemExit("Missing Windows executable header.")
    offset = struct.unpack_from("<I", header, 60)[0]
    if not 64 <= offset <= (folder / name).stat().st_size - 24:
        raise SystemExit("Invalid Windows executable header offset.")
    artifact.seek(offset)
    if artifact.read(4) != b"PE\0\0":
        raise SystemExit("Missing PE signature.")
    artifact.seek(0)
    sha = hashlib.sha256()
    for chunk in iter(lambda: artifact.read(1024 * 1024), b""):
        sha.update(chunk)
    digest = sha.hexdigest()
if (folder / "SHA256SUMS.txt").read_text().strip() != f"{digest}  {name}":
    raise SystemExit("Incorrect installer checksum.")
PY
done
mv "$work" "$output"
printf 'Verified Windows installers under %s\n' "$output"
