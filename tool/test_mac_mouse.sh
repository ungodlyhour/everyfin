#!/usr/bin/env bash
# Clicks in the app that tool/build_macos.sh built, and checks that Flutter hears of it, and that two clicks at its top fill
# the screen, as in the bar of a window. The app gets a home of its own, and its window stays behind the others. It is a
# copy that runs as protected as a signed one, but lets a hand in.
set -euo pipefail
source "$(dirname "$0")/env.sh"
apps=("$root"/apps/client/build/macos/*.app)
own=$(mktemp -d)
trap 'rm -rf "$own"' EXIT
cp -cR "${apps[0]}" "$own/clicked.app"
sed 's|<dict>|<dict><key>com.apple.security.cs.allow-dyld-environment-variables</key><true/><key>com.apple.security.cs.disable-library-validation</key><true/>|' \
  "$root/apps/client/macos/App.entitlements" >"$own/rights.plist"
codesign --force --sign - --options runtime --entitlements "$own/rights.plist" "$own/clicked.app"
clang -fobjc-arc -dynamiclib -framework Cocoa -o "$own/hand.dylib" "$root/tool/device/mac_hand.m"
open -g -n -W --stdout "$own/said" --env HOME="$own" --env CFFIXED_USER_HOME="$own" \
  --env DYLD_INSERT_LIBRARIES="$own/hand.dylib" "$own/clicked.app" --args -AppleActionOnDoubleClick Fill
cat "$own/said"
grep -qx "Clicks arrive" "$own/said"
grep -qx "The window fills the screen" "$own/said"
