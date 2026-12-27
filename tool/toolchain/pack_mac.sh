#!/usr/bin/env bash
# pack_mac.sh <app> [image]   Signs a finished app for Macs, and makes the disk image to hand out when one is named.
# tool/build_macos.sh runs this, on a Mac, and says what APPLE_KEYS is for.
set -euo pipefail
app=$1 image=${2:-}
here=$(cd "$(dirname "$0")" && pwd)
name=$(basename "$app" .app)
# Says no when there is no certificate, and when Apple's part in it is away, which stops no release.
sign() {
  [[ -n ${APPLE_KEYS:-} ]] || return 1
  "$here/sign_apple.sh" "$1" macos && return
  (($? == 75)) || exit 1
  echo "::warning::Apple's clock is away, so $(basename "$1") is not signed by anybody, as it was before there was a certificate. macOS warns about it. When Apple is back, delete the draft and run this job again."
  return 1
}
# What counts as the app is all that is in it now.
is_signed=yes
sign "$app" || { is_signed=; codesign --force --sign - "$app"; }
codesign --verify --deep --strict "$app"
[[ $image ]] || exit 0
folder=$(dirname "$app")/image
mkdir "$folder"
ln -s /Applications "$folder/Applications"
ditto "$app" "$folder/$name.app"
hdiutil create -quiet -srcfolder "$folder" -volname "$name" -fs HFS+ -format ULMO "$image"
rm -r "$folder"
# Apple turns down a signed image around an app that is not.
[[ -z $is_signed ]] || sign "$image" || true
