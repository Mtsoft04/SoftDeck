#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_tool python3 "Install Python 3."

python3 - "$ROOT_DIR" <<'PY'
import re
from pathlib import Path
import subprocess
import sys

root = Path(sys.argv[1])
patterns = {
    "private-key": rb"-----BEGIN (?:RSA |EC |OPENSSH |ENCRYPTED )?PRIVATE KEY-----\r?\n[A-Za-z0-9+/]{24,}",
    "aws-access-key": rb"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b",
    "provider-token": rb"\b(?:sk-proj-|sk-ant-api|sb_secret_|ghp_|github_pat_)[A-Za-z0-9_-]{20,}\b",
    "jwt": rb"\beyJ[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}\b",
}
names = subprocess.check_output(
    ["git", "ls-files", "--cached", "--others", "--exclude-standard", "-z"], cwd=root
).split(b"\0")
findings, scanned = 0, 0
for name in sorted(set(names) - {b""}):
    path = root / name.decode("utf-8", errors="surrogateescape")
    if path.is_symlink() or not path.is_file():
        continue
    data = path.read_bytes()
    if b"\0" in data[:8192]:
        continue
    scanned += 1
    for rule, pattern in patterns.items():
        for match in re.finditer(pattern, data):
            line = data.count(b"\n", 0, match.start()) + 1
            print(f"{path.relative_to(root)}:{line}: {rule}", file=sys.stderr)
            findings += 1
print(f"Scanned {scanned} text files, {findings} findings. Matched values are omitted.")
raise SystemExit(bool(findings))
PY
