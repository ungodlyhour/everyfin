#!/usr/bin/env bash
# Runs the throwaway shop build. An App Store signature cannot be run locally, and an ad hoc one has no team.
set -euo pipefail
source "$(dirname "$0")/env.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app=$work/Everyfin.app
ditto "$root/apps/client/build/macos/Everyfin.app" "$app"
rm "$app/Contents/embedded.provisionprofile"
plutil -replace CFBundleIdentifier -string org.everyfin.sandbox "$app/Contents/Info.plist"
cp "$root/site/public/films/download.mp4" "$app/Contents/Resources/check.mp4"
# Without the hardened runtime, which would insist that the libraries have a team.
codesign --force --sign - --entitlements "$root/apps/client/macos/Shop.entitlements" "$app"
codesign --verify --deep --strict "$app"
codesign -d --entitlements - --xml "$app" | python3 -c 'import plistlib, sys
if not plistlib.loads(sys.stdin.buffer.read())["com.apple.security.app-sandbox"]:
    sys.exit("The sandbox is off")'
open -n -W --stdout "$work/out" --stderr "$work/errors" "$app"
cat "$work/errors" "$work/out"
grep -qx 'The first page, the container and a second of video are there' "$work/out"
