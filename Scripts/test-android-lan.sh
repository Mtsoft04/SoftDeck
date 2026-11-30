#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

case "$#:${1:-}" in
    0:|1:--discovery) local_host="" ;;
    2:--address) local_host="$2" ;;
    *) printf 'Usage: %s [--discovery | --address MAC_LAN_IP]\n' "$0" >&2; exit 2 ;;
esac
case "$local_host" in
    *[!a-zA-Z0-9:.%_-]*) printf 'Enter a LAN IP or .local hostname.\n' >&2; exit 2 ;;
esac

export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
adb="$ANDROID_HOME/platform-tools/adb"
project="$ROOT_DIR/Apps/SoftDeck-Android"
debug_app=com.softmanh.softdeck.debug
runner="$debug_app.test/androidx.test.runner.AndroidJUnitRunner"

"$adb" -d get-state
(cd "$project" && ./gradlew --no-daemon :app:assembleDebug :app:assembleDebugAndroidTest)
"$adb" -d install -r "$project/app/build/outputs/apk/debug/app-debug.apk"
"$adb" -d install -r "$project/app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk"

umask 077
work="$(mktemp -d "${TMPDIR:-/tmp}/softdeck-lan.XXXXXX")"
qr="softdeck-lan-${work##*.}.png"
host_pid=""
cleanup() {
    if [[ -n "$host_pid" ]]; then
        touch "$work/finished"
        wait "$host_pid" || true
        "$adb" -d shell "run-as $debug_app rm -f files/$qr" >/dev/null 2>&1 || true
    fi
    rm -f "$work/key.pem" "$work/identity.p12" "$work/invitation.png"
    printf 'LAN test logs: %s\n' "$work"
}
trap cleanup EXIT

openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -sha256 -nodes \
    -subj '/CN=SoftDeck Android LAN Test' -days 1 -keyout "$work/key.pem" -out "$work/cert.pem"
openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" \
    -out "$work/identity.p12" -passout pass:softdeck-local-test

SOFTDECK_ANDROID_LAN_TEST_DIRECTORY="$work" swift test --package-path Packages/SoftDeckNetworking \
    --filter physicalAndroidPairsAndControlsARealLANServer > "$work/macos.log" 2>&1 &
host_pid=$!
for ((attempt=0; attempt<120; attempt++)); do
    if [[ -s "$work/invitation.png" && -s "$work/control-port" ]]; then break; fi
    if ! kill -0 "$host_pid" 2>/dev/null; then cat "$work/macos.log"; exit 1; fi
    sleep 1
done
[[ -s "$work/invitation.png" && -s "$work/control-port" ]] || {
    cat "$work/macos.log"
    printf 'The Mac test Agent did not advertise in time.\n' >&2
    exit 1
}

"$adb" -d shell "run-as $debug_app mkdir -p files"
"$adb" -d shell -T "run-as $debug_app sh -c 'cat > files/$qr'" < "$work/invitation.png"
set -- -w -r -e class 'com.softmanh.softdeck.PhysicalAgentLanTest#discoversPairsAndControlsTheMacTestAgent' -e softdeckTestQrFile "$qr"
if [[ -n "$local_host" ]]; then
    set -- "$@" -e softdeckTestHost "$local_host" \
        -e softdeckPairingPort "$(cat "$work/pairing-port")" -e softdeckControlPort "$(cat "$work/control-port")"
fi
"$adb" -d shell am instrument "$@" "$runner" > "$work/android.log"
touch "$work/finished"
host_result=0
wait "$host_pid" || host_result=$?
if [[ "$host_result" != 0 ]] || ! grep -q '^OK (1 test)' "$work/android.log"; then
    cat "$work/android.log" "$work/macos.log"
    exit 1
fi
android_code="$(sed -n 's/^INSTRUMENTATION_STATUS: softdeckTestCode=//p' "$work/android.log" | tr -d '\r')"
[[ -n "$android_code" && "$android_code" == "$(cat "$work/code")" && -f "$work/paired" && -f "$work/denied" \
    && -f "$work/revoked" && -f "$work/resource-action" && "$(cat "$work/action")" == mute ]]
printf 'Passed QR decoding, matching codes, pinning, WSS, Studio resources, audio authorization and revocation.\n'
