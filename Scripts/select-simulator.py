"""Return an available iPhone or iPad UDID from simctl JSON."""

import json
import re
import sys

sdk_version = tuple(int(part) for part in sys.argv[1].split("."))
candidates = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    match = re.search(r"\.iOS-(\d+(?:-\d+)*)$", runtime)
    if match is None:
        continue
    version = tuple(int(part) for part in match[1].split("-"))
    if version < (17,) or version[:2] > sdk_version[:2]:
        continue
    for device in devices:
        name = device["name"]
        device_type = device.get("deviceTypeIdentifier", "").rsplit(".", 1)[-1]
        is_iphone = device_type.startswith("iPhone") or name.startswith("iPhone")
        is_ipad = device_type.startswith("iPad") or name.startswith("iPad")
        if device.get("isAvailable") and (is_iphone or is_ipad):
            candidates.append((version, is_iphone, name, device["udid"]))

if candidates:
    print(max(candidates)[-1])
