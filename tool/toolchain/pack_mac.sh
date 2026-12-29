#!/usr/bin/env bash
# pack_mac.sh <app> [image]   Signs a finished app for Macs, and makes the disk image to hand out when one is named.
# tool/build_macos.sh runs this, on a Mac, and says what APPLE_KEYS is for.
# Apple's certificate signs all of it or nothing: Apple looks only through a signed image, and macOS ends an app that has a library of
# somebody else. So it signs a copy, and the app stays as it was built until the last signature is there.
set -euo pipefail
app=$1 image=${2:-}
here=$(cd "$(dirname "$0")" && pwd)
name=$(basename "$app" .app)
work=$(mktemp -d "$(dirname "$app")/packing.XXXXXX")
trap 'rm -rf "$work"' EXIT

make_image() {
  local app=$1 image=$2 content=$work/content said tries=1
  mkdir "$content"
  ln -s /Applications "$content/Applications"
  ditto "$app" "$content/$name.app"
  # On GitHub's Macs this fails now and then with nothing wrong with the app.
  until said=$(hdiutil create -ov -srcfolder "$content" -volname "$name" -fs HFS+ -format ULMO "$image" 2>&1); do
    echo "$said"
    ((tries++ < 3)) || return 1
    sleep 10
  done
  rm -r "$content"
}

is_signed=
# Only what is wrong ends this. Apple's part in it being away stops no release.
sign() {
  local code=0
  "$here/sign_apple.sh" "$1" macos || code=$?
  case $code in
    0) ;;
    75) is_signed= ;;
    *) exit "$code" ;;
  esac
}

if [[ -n ${APPLE_KEYS:-} ]]; then
  is_signed=yes
  # The app and its image wait together.
  SIGNING_SINCE=$(date +%s)
  export SIGNING_SINCE
  signed_app=$work/$name.app signed_image=$work/$(basename "$image")
  ditto "$app" "$signed_app"
  sign "$signed_app"
  if [[ $is_signed && $image ]]; then
    make_image "$signed_app" "$signed_image"
    sign "$signed_image"
  fi
  [[ $is_signed ]] ||
    echo "::warning::Apple's clock is away, so nobody has signed the app and its image, as it was before there was a certificate. macOS warns about it. When Apple is back, delete the draft and run this job again."
fi
if [[ $is_signed ]]; then
  rm -rf "$app"
  mv "$signed_app" "$app"
  [[ -z $image ]] || mv -f "$signed_image" "$image"
else
  codesign --force --sign - "$app"
  codesign --verify --deep --strict "$app"
  [[ -z $image ]] || make_image "$app" "$image"
fi
