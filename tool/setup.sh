#!/usr/bin/env bash
# Installs the pinned toolchain. Safe to run again. With "check" only what tool/check.sh needs, with "linux" only what
# tool/build_linux.sh does, with "android" only what tool/build_android.sh does, with "webos" only what tool/build_webos.sh
# does, with "web" only what tool/build_web.sh does, and on a Mac with "macos", "ios" or "tvos" only what
# tool/build_macos.sh, tool/build_ios.sh or tool/build_tvos.sh does. With "browsers" it fetches the old ones that
# tool/test_cast_page.sh is worth most with, which nothing else needs, and with "plugin" it makes the container that
# tool/build_plugin.sh and tool/test_plugin.sh use.
# The part for LG is not in the whole: its compiler alone is 370 MB, and where GitHub has no engine for these TVs, as after a change
# to it, one is made here, which takes long. See tool/toolchain/webos_engine.sh.
# WITH_LG_KIT=yes brings LG's kit in its place, which needs a person who agrees to a contract, see tool/toolchain/webos_parts.sh.
set -euo pipefail
source "$(dirname "$0")/env.sh"
part=${1:-all}
if [ "$part" = webos ] && [ "${WITH_LG_KIT:-}" = yes ]; then
  exec "$root/tool/toolchain/webos_parts.sh"
fi

if [ "$part" = plugin ]; then
  exec docker build -t "$plugin_image" -f "$root/tool/toolchain/plugin.Dockerfile" "$root/plugin"
fi

if [ "$part" = browsers ]; then
  for browser in "${old_browsers[@]}"; do
    IFS=: read -r version build checksum <<<"$browser"
    folder=$root/.toolchain/browsers/$version
    [ ! -d "$folder" ] || continue
    mkdir -p "$folder.new"
    curl -fsSL -o "$folder.zip" "https://commondatastorage.googleapis.com/chromium-browser-snapshots/Linux_x64/$build/chrome-linux.zip"
    echo "$checksum  $folder.zip" | sha256sum --check --quiet
    unzip -q "$folder.zip" -d "$folder.new"
    rm "$folder.zip"
    mv "$folder.new" "$folder"
  done
  exit
fi

# A tag can be moved to other code later, so the commit counts.
fetch() {
  local address=$1 version=$2 commit=$3 folder=$4
  [ -d "$folder" ] || git clone --depth 1 --branch "$version" "$address" "$folder"
  if [ "$(git -C "$folder" rev-parse HEAD)" != "$commit" ]; then
    echo "$folder is not version $version. Remove it and run this again."
    exit 1
  fi
}

needs() { [ "$part" = all ] || [ "$part" = "$1" ]; }

if needs check; then
  fetch https://github.com/flutter-tizen/flutter-tizen.git "$flutter_tizen_version" "$flutter_tizen_commit" "$FLUTTER_TIZEN_ROOT"
  "$flutter_tizen" --version
fi
fetch https://github.com/flutter/flutter.git "$flutter_version" "$flutter_commit" "$OFFICIAL_FLUTTER_ROOT"
case $part in
macos) exec "$flutter" --no-version-check precache --macos --no-android --no-ios --no-web ;;
ios) exec "$flutter" --no-version-check precache --ios --no-android --no-macos --no-web ;;
tvos) exec "$root/tool/toolchain/tvos_parts.sh" ;;
esac
"$flutter" --version
[ "$part" != webos ] || exec "$root/tool/toolchain/webos_engine.sh"
if needs linux; then
  "$flutter" precache --linux --no-android --no-ios --no-web
  docker build -t "$linux_image" -f "$root/tool/toolchain/linux.Dockerfile" "$root/tool/toolchain"
fi
if needs web; then
  "$flutter" precache --web --no-linux --no-android --no-ios
  found=$("$root/tool/toolchain/web_letters.py" "$OFFICIAL_FLUTTER_ROOT" "$web_letters")
  [ "$found" = "$web_letters_checksum" ] || { echo "The letters in $web_letters are not those that were looked at: $found"; exit 1; }
  if [ "$(cat "$hls/version" 2>/dev/null)" != "$hls_version" ]; then
    rm -rf "$hls"
    mkdir -p "$hls"
    curl -fsSL -o "$hls/package.tgz" "https://registry.npmjs.org/hls.js/-/hls.js-$hls_version.tgz"
    echo "$hls_checksum  $hls/package.tgz" | sha256sum --check --quiet
    tar --extract --gzip --file "$hls/package.tgz" --directory "$hls" --strip-components=1 package/LICENSE package/dist/hls.min.js
    rm "$hls/package.tgz"
    echo "$hls_version" >"$hls/version"
  fi
fi
if needs android; then
  "$flutter" precache --android --no-linux --no-ios --no-web
  docker build -t "$android_image" -f "$root/tool/toolchain/android.Dockerfile" "$root/tool/toolchain"
fi
if [ "$part" = all ]; then
  docker build --build-arg "BUILDER_ID=$(id -u)" -t "$tizen_image" "$root/tool/toolchain"
fi
if needs check; then
  for package in packages/jellyfin_api packages/core packages/cast apps/light; do (cd "$root/$package" && "$dart" pub get --enforce-lockfile); done
  (cd "$root/apps/client" && "$flutter_tizen" pub get --enforce-lockfile)
fi
