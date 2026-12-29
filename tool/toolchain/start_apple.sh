#!/usr/bin/env bash
# Starts the app on a simulated device and sees whether it stays open, on a Mac with Xcode: tool/toolchain/start_apple.sh ios <Everyfin.app>
# "tvos" is for an Apple TV. The app is one of tool/build_ios.sh simulator or tool/build_tvos.sh simulator. Some things end an app right at
# its start, and nothing says so when it is built, such as a job in the background that Info.plist does not name.
# What is on the screen then lands beside the app, as start.png.
set -euo pipefail

case ${1:-} in
  ios) kind=iPhone ;;
  tvos) kind='Apple TV' ;;
  *) sed -n '2,/^set/s/^# \{0,1\}//p' "$0" >&2 && exit 2 ;;
esac
app=$2
# In seconds. The first start of a build for development takes longest.
patience=30

line=$(grep -m 1 -E "^ +$kind" <<<"$(xcrun simctl list devices available)" || true)
device=$(sed -nE 's/.* \(([0-9A-F-]{36})\) .*/\1/p' <<<"$line")
if [[ -z $device ]]; then
  echo "This Mac has no simulated $kind"
  exit 1
fi
trap 'xcrun simctl shutdown "$device" || true' EXIT
echo "Starting${line%%(*}"
began=$(mktemp)

# limited <seconds> <command>. A Mac has no timeout of its own.
limited() { perl -e 'alarm shift; exec @ARGV' "$@"; }

# What launch answers with is the ID of the app and the number of its process, which is one of this Mac.
open_app() {
  xcrun simctl boot "$device" &&
    limited 360 xcrun simctl bootstatus "$device" && # It says what it waits for.
    echo "Installing" &&
    limited 90 xcrun simctl install "$device" "$app" &&
    echo "Opening" &&
    started=$(limited 90 xcrun simctl launch "$device" "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")")
}

# At GitHub any of these can hang for good. A device that starts anew has got over that.
if ! open_app; then
  echo "The simulated device does not answer. Once more."
  limited 60 xcrun simctl shutdown "$device" || true
  open_app
fi
number=${started##* }
for ((left = patience; left > 0; left--)); do
  if ! kill -0 "$number" 2>/dev/null; then
    echo "It has ended by itself after $((patience - left)) seconds"
    find ~/Library/Logs/DiagnosticReports -name 'Everyfin*' -newer "$began" -exec head -c 8000 {} +
    exit 1
  fi
  sleep 1
done
xcrun simctl io "$device" screenshot "$(dirname "$app")/start.png"
echo "It stays open on a simulated $kind"
