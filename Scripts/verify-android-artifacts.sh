#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
case "$#" in 2) ;; *) printf 'Usage: %s file [debug|staging|signed-release|unsigned-release|bundle]\n' "$0" >&2; exit 2 ;; esac
file="$1"
kind="$2"
tool="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}/build-tools/36.0.0"
unzip -tq "$file"
case "$kind" in
    bundle)
        unzip -Z1 "$file" | awk '$0 == "base/manifest/AndroidManifest.xml" { manifest=1 }
            $0 == "BundleConfig.pb" { config=1 } END { exit !(manifest && config) }'
        if [[ -n "${SOFTDECK_BUNDLETOOL_JAR:-}" ]]; then
            java -jar "$SOFTDECK_BUNDLETOOL_JAR" validate --bundle="$file"
            java -jar "$SOFTDECK_BUNDLETOOL_JAR" dump manifest --bundle="$file" |
                python3 -c 'import sys
import xml.etree.ElementTree as ET
root = ET.parse(sys.stdin).getroot()
android = "{http://schemas.android.com/apk/res/android}"
sdk = root.find("uses-sdk")
assert root.get("package") == "com.softmanh.softdeck"
assert root.get(android + "versionName") == sys.argv[1]
assert root.get(android + "versionCode") == sys.argv[2]
assert sdk.get(android + "minSdkVersion") == "26" and sdk.get(android + "targetSdkVersion") == "36"' "$SOFTDECK_VERSION" "$SOFTDECK_BUILD_NUMBER"
        fi
        require_tool jarsigner "Install the JDK to verify the bundle signature."
        bundle_status=$(LC_ALL=C jarsigner -J-Duser.language=en -J-Duser.country=US -verify "$file")
        if android_release_signing_configured; then
            printf '%s\n' "$bundle_status" | grep -Fx 'jar verified.'
        else
            printf '%s\n' "$bundle_status" | grep -Fx 'jar is unsigned.'
        fi
        ;;
    debug|staging|signed-release|unsigned-release)
        package=com.softmanh.softdeck
        version="$SOFTDECK_VERSION"
        if [[ "$kind" == debug ]]; then package+=.debug; fi
        if [[ "$kind" == staging ]]; then package+=.staging; version+=-staging; fi
        info=$("$tool/aapt" dump badging "$file")
        printf '%s\n' "$info" | grep -F "package: name='$package' versionCode='$SOFTDECK_BUILD_NUMBER' versionName='$version'"
        printf '%s\n' "$info" | grep -Fx "sdkVersion:'26'"
        printf '%s\n' "$info" | grep -Fx "targetSdkVersion:'36'"
        printf '%s\n' "$info" | grep -E '^(native-code|uses-permission):'
        if [[ "$kind" == unsigned-release ]]; then
            python3 - "$file" <<'PY_APK'
import sys
import zipfile
from pathlib import Path

path = Path(sys.argv[1])
with zipfile.ZipFile(path) as archive:
    legacy = any(item.upper().startswith("META-INF/") and item.upper().endswith((".RSA", ".DSA", ".EC", ".SF"))
                 for item in archive.namelist())
    with path.open("rb") as handle:
        handle.seek(max(0, archive.start_dir - 16))
        modern = handle.read(16) == b"APK Sig Block 42"
if legacy or modern:
    raise SystemExit("Unexpected APK signature material.")
PY_APK
        else
            "$tool/apksigner" verify --verbose --print-certs "$file"
        fi
        ;;
    *) printf 'Unknown artifact type.\n' >&2; exit 2 ;;
esac
