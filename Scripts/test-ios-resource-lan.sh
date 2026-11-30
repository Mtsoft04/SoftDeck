#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

if [[ $# != 2 ]]; then
    printf 'Usage: %s IPHONE_DEVICE_ID MAC_LAN_IPV4\n' "$0" >&2
    exit 2
fi
phone="$1"
host="$2"
case "$host" in
    ""|*[!0-9.]*) printf 'Enter the local IPv4 address of the Mac.\n' >&2; exit 2 ;;
esac

build_dir="$SOFTDECK_OUTPUT_DIR/SoftDeck-iOS"
xcode=(xcodebuild -workspace SoftDeck.xcworkspace -scheme SoftDeck-iOS -configuration Debug
    -destination "platform=iOS,id=$phone" -derivedDataPath "$build_dir" -only-testing:SoftDeckUnitTests)
team="${SOFTDECK_IOS_DEVELOPMENT_TEAM:-}"
if [[ -z "$team" ]]; then
    team="$("${xcode[@]}" -showBuildSettings 2>/dev/null |
        awk '/^    DEVELOPMENT_TEAM = / && !found { print $3; found=1 }')"
fi
[[ -n "$team" ]] || { printf 'Set SOFTDECK_IOS_DEVELOPMENT_TEAM to the app development team.\n' >&2; exit 1; }
umask 077
work="$(mktemp -d /tmp/softdeck-1811-ios-lan.XXXXXX)"
printf 'LAN test logs: %s\n' "$work"
"${xcode[@]}" DEVELOPMENT_TEAM="$team" build-for-testing > "$work/build.log" 2>&1
swift test --package-path Packages/SoftDeckNetworking --filter physicalAndroidPairsAndControlsARealLANServer \
    > "$work/fixture-build.log" 2>&1
host_pid=""
cleanup() {
  if [[ -n "$host_pid" ]]; then
    touch "$work/finished"
    wait "$host_pid" || true
  fi
  rm -f "$work/key.pem" "$work/identity.p12" "$work/ios-invitation" "$work/invitation.png"
}
trap cleanup EXIT
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -sha256 -nodes \
    -subj '/CN=SoftDeck iOS LAN Test' -days 1 -keyout "$work/key.pem" -out "$work/cert.pem"
openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" \
    -out "$work/identity.p12" -passout pass:softdeck-local-test
SOFTDECK_EXPECT_IOS_TEST_PEER=1 SOFTDECK_ANDROID_LAN_TEST_DIRECTORY="$work" \
    swift test --package-path Packages/SoftDeckNetworking --skip-build \
      --filter physicalAndroidPairsAndControlsARealLANServer > "$work/host.log" 2>&1 &
host_pid=$!
for ((attempt=0; attempt<40; attempt++)); do
  if [[ -s "$work/ios-invitation" && -s "$work/control-port" ]]; then break; fi
  if ! kill -0 "$host_pid" 2>/dev/null; then cat "$work/host.log"; exit 1; fi
  sleep 1
done
[[ -s "$work/ios-invitation" && -s "$work/control-port" ]]
export TEST_RUNNER_SOFTDECK_IOS_RESOURCE_INVITATION="$(cat "$work/ios-invitation")"
export TEST_RUNNER_SOFTDECK_IOS_RESOURCE_HOST="$host"
export TEST_RUNNER_SOFTDECK_IOS_PAIRING_PORT="$(cat "$work/pairing-port")"
export TEST_RUNNER_SOFTDECK_IOS_CONTROL_PORT="$(cat "$work/control-port")"
if ! "${xcode[@]}" -parallel-testing-enabled NO test-without-building > "$work/iphone.log" 2>&1; then
    tail -35 "$work/iphone.log" >&2
    exit 1
fi
touch "$work/finished"
wait "$host_pid"
[[ -f "$work/resource-action" ]]
rg 'physicalIOSDownloadsAndOpensAnApprovedResource|TEST EXECUTE SUCCEEDED' "$work/iphone.log"
