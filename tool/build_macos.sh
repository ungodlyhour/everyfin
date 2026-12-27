#!/usr/bin/env bash
# Builds the app for Macs with Apple silicon, on such a Mac with Xcode, after tool/setup.sh macos. Extra arguments go to
# the build. The app lands in apps/client/build/macos, with the disk image to hand out beside it.
# DEV_BRIDGE=http://127.0.0.1:8787 builds the development version: a separate app beside the real one, with settings of
# its own, that reports to tool/device/bridge.py. APP_SUFFIX=rig names another one.
# APPLE_KEYS=<folder> signs both with a "Developer ID Application" of Apple, see tool/toolchain/sign_apple.sh. After that
# tool/toolchain/notarise.py has Apple look through the image. Without such a folder nobody has signed it, and macOS warns about it.
set -euo pipefail
source "$(dirname "$0")/env.sh"
name=Everyfin
if [[ -n ${DEV_BRIDGE:-} ]]; then
  suffix=${APP_SUFFIX:-dev}
  name="$name ($suffix)"
  # Flutter hands these on to Xcode.
  export FLUTTER_XCODE_PRODUCT_NAME=$name FLUTTER_XCODE_PRODUCT_BUNDLE_IDENTIFIER=org.everyfin.$suffix
  set -- "--dart-define=DEV_BRIDGE=$DEV_BRIDGE" "$@"
fi
# Says no when there is no certificate, and when Apple's part in it is away, which stops no release.
sign() {
  [[ -n ${APPLE_KEYS:-} ]] || return 1
  "$root/tool/toolchain/sign_apple.sh" "$1" macos && return
  (($? == 75)) || exit 1
  echo "::warning::Apple's clock is away, so $(basename "$1") is not signed by anybody, as it was before there was a certificate. macOS warns about it. When Apple is back, delete the draft and run this job again."
  return 1
}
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
  "${flutter[@]}" build macos --no-pub --release --target lib/main_macos.dart "$@"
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
# What counts as the app is all that is in it now.
is_signed=yes
sign "$app" || { is_signed=; codesign --force --sign - "$app"; }
codesign --verify --deep --strict "$app"
if grep -rlF "$root" "$app"; then
  echo "The files above name the Mac that they were built on"
  exit 1
fi
if [[ -z ${DEV_BRIDGE:-} ]]; then
  version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
  image=$folder/image
  mkdir "$image"
  ln -s /Applications "$image/Applications"
  ditto "$app" "$image/$name.app"
  hdiutil create -quiet -srcfolder "$image" -volname "$name" -fs HFS+ -format ULMO "$folder/everyfin-$version.dmg"
  rm -r "$image"
  # Apple turns down a signed image around an app that is not.
  [[ -z $is_signed ]] || sign "$folder/everyfin-$version.dmg" || true
fi
du -sh "$folder"/*
