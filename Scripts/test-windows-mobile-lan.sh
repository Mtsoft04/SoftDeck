#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
if [[ $# != 1 || ! "$1" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then
    printf 'Usage: %s MAC_PRIVATE_IPV4\n' "$0" >&2
    exit 2
fi
cd "$ROOT_DIR"
umask 077
work="$(mktemp -d /tmp/softdeck-android-windows.XXXXXX)"
echo "$work"
host="$1"
dotnet="${SOFTDECK_DOTNET:-dotnet}"
require_tool "$dotnet" "Install .NET 10 or set SOFTDECK_DOTNET."
adb="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}/platform-tools/adb"
app=com.softmanh.softdeck.debug
runner="$app.test/androidx.test.runner.AndroidJUnitRunner"
project="$ROOT_DIR/Apps/SoftDeck-Android"
file="windows-lan-${work##*.}"
"$adb" -d get-state
SOFTDECK_DOTNET="$dotnet" "$ROOT_DIR/Scripts/test-windows.sh"
(cd "$project" && ./gradlew --no-daemon :app:assembleDebug :app:assembleDebugAndroidTest)
"$adb" -d install -r "$project/app/build/outputs/apk/debug/app-debug.apk"
"$adb" -d install -r "$project/app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk"
"$dotnet" Apps/SoftDeck-Windows/SoftDeck.Windows.Tests/bin/Release/net10.0/SoftDeck.Windows.Tests.dll --lan-fixture "$host" "$work" > "$work/server.log" 2>&1 &
pid=$!
cleanup() {
    touch "$work/finished"
    wait "$pid" || true
    "$adb" -d shell "run-as $app rm -f files/$file" >/dev/null || true
}
trap cleanup EXIT
for ((i=0; i<50; i++)); do
    [[ ! -s "$work/invitation" ]] || break
    kill -0 "$pid" || { cat "$work/server.log"; exit 1; }
    sleep .1
done
test -s "$work/invitation"
"$adb" -d shell "run-as $app mkdir -p files"
"$adb" -d shell -T "run-as $app sh -c 'cat > files/$file'" < "$work/invitation"
"$adb" -d shell am instrument -w -r -e class 'com.softmanh.softdeck.PhysicalAgentLanTest#pairsAndControlsTheWindowsTestAgent' \
   -e softdeckWindowsInvitation "$file" -e softdeckWindowsHost "$host" "$runner" > "$work/android.log" &
test_pid=$!
for ((i=0; i<160; i++)); do
    if grep -q 'softdeckTestOpened=true' "$work/android.log"; then touch "$work/revoke"; break; fi
    kill -0 "$test_pid" 2>/dev/null || break
    sleep .25
done
wait "$test_pid"
if ! grep -q '^OK (1 test)' "$work/android.log"; then
    sed '/^INSTRUMENTATION_STATUS: softdeckTestCode=/d' "$work/android.log"
    cat "$work/server.log"
    exit 1
fi
android_code="$(sed -n 's/^INSTRUMENTATION_STATUS: softdeckTestCode=//p' "$work/android.log" | tr -d '\r')"
[[ "$android_code" == "$(cat "$work/code")" && "$(cat "$work/opened")" == android ]]
[[ "$(paste -sd, "$work/launch-order")" == first,first,second ]]
printf 'Passed Windows Deck download, ordered Macro dispatch, resource authorization and revocation on the physical Android device.\n'
