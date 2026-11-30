#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
require_tool python3 "Install Python 3."

project="$ROOT_DIR/Apps/SoftDeck-Android"
case "${1:-}" in
    "") inventory="$project/gradle/verification-metadata.xml" ;;
    --runtime) inventory="$project/app/build/reports/release-runtime-coordinates.txt" ;;
    *) printf 'Usage: %s [--runtime]\n' "$0" >&2; exit 2 ;;
esac
[[ -s "$inventory" ]] || { printf 'Generate the release runtime coordinates with :app:writeReleaseRuntimeCoordinates first.\n' >&2; exit 1; }

python3 - "$inventory" <<'PY'
import json
import sys
from pathlib import Path
from urllib.request import Request, urlopen
from xml.etree import ElementTree

inventory = Path(sys.argv[1])
if inventory.suffix == ".xml":
    metadata = ElementTree.parse(inventory)
    coordinates = sorted({
        (f'{node.attrib["group"]}:{node.attrib["name"]}', node.attrib["version"])
        for node in metadata.findall(".//{*}component")
    })
else:
    coordinates = [line.rsplit(":", 1) for line in inventory.read_text().splitlines() if line]
    coordinates = [tuple(coordinate) for coordinate in coordinates]
if not coordinates:
    raise SystemExit("No verified Maven dependencies were found.")
queries = [{"package": {"ecosystem": "Maven", "name": name}, "version": version}
           for name, version in coordinates]
next_page = list(range(len(queries)))
findings = set()
while next_page:
    batch = next_page
    next_page = []
    request = Request(
        "https://api.osv.dev/v1/querybatch",
        data=json.dumps({"queries": [queries[index] for index in batch]}).encode(),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urlopen(request, timeout=30) as response:
        results = json.load(response)["results"]
    if len(results) != len(batch):
        raise SystemExit("OSV returned an unexpected number of results.")
    for index, result in zip(batch, results):
        for advisory in result.get("vulns", ()):
            findings.add((*coordinates[index], advisory["id"]))
        token = result.get("next_page_token")
        if token:
            if token == queries[index].get("page_token"):
                raise SystemExit("OSV returned a repeated pagination token.")
            queries[index]["page_token"] = token
            next_page.append(index)
for coordinate, version, advisory in sorted(findings):
    print(f"{coordinate}:{version} {advisory}")
print(f"Checked {len(coordinates)} Maven coordinates. Found {len(findings)} advisory matches.")
raise SystemExit(bool(findings))
PY
