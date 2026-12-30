#!/usr/bin/env bash
# Builds the app for Macs with Apple silicon, on such a Mac with Xcode, after tool/setup.sh macos. Extra arguments go to
# the build. The app lands in apps/client/build/macos, with the disk image to hand out beside it.
# DEV_BRIDGE=http://127.0.0.1:8787 builds the development version: a separate app beside the real one, with settings of
# its own, that reports to tool/device/bridge.py. APP_SUFFIX=rig names another one.
# APPLE_KEYS=<folder> signs both with a "Developer ID Application" of Apple, see tool/toolchain/sign_apple.sh. After that
# tool/toolchain/notarise.py has Apple look through the image. Without such a folder nobody has signed it, and macOS warns about it.
# FOR_SHOPS=yes makes a sandboxed app and a signed package for TestFlight with the separate keys in docs/apple.md.
set -euo pipefail
source "$(dirname "$0")/env.sh"
name=Everyfin
target=lib/main_macos.dart
if [[ ${FOR_SHOPS:-} == yes ]]; then
  check_apple_keys
  [[ -n ${APPLE_KEYS:-} ]] || { echo "The Mac shop needs APPLE_KEYS. See docs/apple.md for a certificate to try"; exit 1; }
  number=$(build_number)
  export FLUTTER_XCODE_SWIFT_ACTIVE_COMPILATION_CONDITIONS=FOR_SHOPS
  set -- --dart-define=FOR_SHOPS=yes --build-number "$number" "$@"
  if [[ ${TRY_SIGNING:-} == yes ]]; then
    target=lib/dev/mac_sandbox.dart
  fi
elif [[ -n ${DEV_BRIDGE:-} ]]; then
  suffix=${APP_SUFFIX:-dev}
  name="$name ($suffix)"
  # Flutter hands these on to Xcode.
  export FLUTTER_XCODE_PRODUCT_NAME=$name FLUTTER_XCODE_PRODUCT_BUNDLE_IDENTIFIER=org.everyfin.$suffix
  set -- "--dart-define=DEV_BRIDGE=$DEV_BRIDGE" "$@"
fi
"$root/tool/build_mac_player.sh"
# Nothing for Intel. Without the last one, Flutter would fetch the history of all its versions.
export FLUTTER_MACOS_ARM64_ONLY=true
flutter=("$flutter" --no-version-check)
copy=$root/.toolchain/macos
copy_code "$copy"
# Xcode would sign only what it made anew, and the app counts as changed once the code in it is.
rm -rf "$copy/apps/client/build/macos/Build/Products"
(
  cd "$copy/apps/client"
  "${flutter[@]}" pub get --enforce-lockfile
  "${flutter[@]}" build macos --no-pub --release --target "$target" "--dart-define=TRY_SIGNING=${TRY_SIGNING:-no}" "$@"
)

folder=$root/apps/client/build/macos
app=$folder/$name.app
rm -rf "$folder"
mkdir -p "$folder"
ditto "$copy/apps/client/build/macos/Build/Products/Release/$name.app" "$app"
ditto "$root/.toolchain/mac_player/lib" "$app/Contents/Frameworks"
licences=$app/Contents/Resources/licences
ditto "$root/.toolchain/mac_player/licences" "$licences"
# The LGPL asks to say what was changed, and to hand out the scripts that built it.
cp "$root"/tool/toolchain/{mac_player{.sh,_ffmpeg.patch,_mpv.patch},player_parts.sh} "$licences/"
if grep -rlF "$root" "$app"; then
  echo "The files above name the Mac that they were built on"
  exit 1
fi
check_without_google "$app"
if [[ ${FOR_SHOPS:-} == yes ]]; then
  check_for_shops "$app"
  info=$app/Contents/Info.plist
  plutil -insert ITSAppUsesNonExemptEncryption -bool NO "$info"
  [[ $(plutil -extract CFBundleVersion raw "$info") == "$number" ]] || { echo "The Mac app needs build number $number"; exit 1; }
  python3 "$root/tool/apple_app.py" "$app"
  version=$(plutil -extract CFBundleShortVersionString raw "$info")
  "$root/tool/toolchain/sign_apple.sh" "$app" macos "$folder/everyfin-$version.pkg"
  du -sh "$folder"/*
  exit
fi
image=
if [[ -z ${DEV_BRIDGE:-} ]]; then
  version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
  image=$folder/everyfin-$version.dmg
fi
"$root/tool/toolchain/pack_mac.sh" "$app" "$image"
du -sh "$folder"/*
