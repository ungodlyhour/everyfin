#!/usr/bin/env bash
# The way with LG's kit, for tool/build_webos.sh with WITH_LG_KIT=yes. It goes away once a package without that kit was seen on a
# real TV, together with webos_parts.sh, webos_older_flutter.sh, webos.txt, webos_lg_kit.patch, the two lock files, CMakeLists.txt,
# main.cc, user_build.cmake and flutter-conf.json in apps/client/webos, and the two analyses with LG's Flutters in tool/check.sh.
# WITH_LG_KIT=yes tool/setup.sh webos brings what this needs. Beyond what tool/build_webos.sh knows there are these:
# WINDOW_LOG=yes has that log hold all that the app and the window system of the TV say to each other.
# WITHOUT_PERMISSIONS=yes leaves out the list of what the app may ask the TV. With one, a TV with webOS 26 holds the app to it, and
# without it that TV says what it would answer to anybody.
# WEBOS_NDK_VERSION=12.0.0 builds for webOS 27 and later. With 11.2.0 it is for the first TVs with webOS 26, if what is made with
# 11.4.0 does not open there. Each needs tool/setup.sh webos with the same version.
set -euo pipefail
source "$(dirname "$0")/../env.sh"
engine=$(sed -nE "s/^$webos_ndk_version engine ([^ ]*arm-release\.zip) .*/\1/p" "$root/tool/toolchain/webos.txt")
for part in "$FLUTTER_WEBOS_ROOT" "$WEBOS_NDK_ROOT/$webos_ndk_version" "$WEBOS_NDK_ROOT/downloads/${engine:-of NDK $webos_ndk_version}"; do
  [ -e "$part" ] || { echo "$part is missing. WITH_LG_KIT=yes tool/setup.sh webos brings it."; exit 1; }
done

copy=$root/.toolchain/webos
copy_code "$copy"
# LG's engine has names of its own for what the app asks it, and brings a library that the other one does without.
patch -d "$copy" -p1 --quiet <"$root/tool/toolchain/webos_lg_kit.patch"
# This Flutter brings older packages along than the others do.
if [ "$webos_ndk_version" = 11.2.0 ]; then
  "$root/tool/toolchain/webos_older_flutter.sh" "$copy/apps/client"
else
  cp "$root/apps/client/webos/pubspec.lock" "$copy/apps/client/"
fi
if [[ -n ${WITH_FILES:-} ]]; then
  find "$WITH_FILES" -maxdepth 1 -type f -exec cp {} "$copy/apps/client/webos/meta/" \;
fi
suffix=${APP_SUFFIX:-${DEV_BRIDGE:+dev}}
if [[ -n $suffix ]]; then
  sed -i -E "s/(\"id\": \"[^\"]+)/\1.$suffix/; s/(\"title\": \"[^\"]+)/\1 ($suffix)/" "$copy/apps/client/webos/meta/appinfo.json"
  if [[ ${WINDOW_LOG:-} == yes ]]; then
    # The program puts all of this into its environment, and there the library for Wayland looks for it.
    sed -i '1a \  "WAYLAND_DEBUG": "1",' "$copy/apps/client/webos/meta/flutter-conf.json"
  fi
  if [[ -n ${DEV_BRIDGE:-} ]]; then
    set -- "--dart-define=DEV_BRIDGE=$DEV_BRIDGE" "$@"
  fi
elif [[ ${WITHOUT_PERMISSIONS:-} == yes ]]; then
  echo "WITHOUT_PERMISSIONS is only for development builds."
  exit 1
fi
[[ ${FOR_SHOPS:-} != yes ]] || set -- --dart-define=FOR_SHOPS=yes "$@"
[ -z "${WINDOW_SIZE:-}" ] || sed -i -E "s/(\"resolution\": \")[^\"]+/\1$WINDOW_SIZE/" "$copy/apps/client/webos/meta/appinfo.json"
docker run --rm --user "$(id -u):$(id -g)" --memory "${BUILD_MEMORY:-8g}" --cpus "${BUILD_CPUS:-6}" \
  -v "$copy:/everyfin" -v "$FLUTTER_WEBOS_ROOT:$FLUTTER_WEBOS_ROOT" -v "$WEBOS_NDK_ROOT:/webos-ndk:ro" -v "$PUB_CACHE:$PUB_CACHE" \
  -e HOME=/tmp -e PUB_CACHE="$PUB_CACHE" -e FLUTTER_SUPPRESS_ANALYTICS=true \
  -e WEBOS_FLUTTER_NDK_ENV="/webos-ndk/$webos_ndk_version/environment-setup-ca9v1-webosmllib32-linux-gnueabi" \
  -e WEBOS_ENGINE_LOCAL_PATH="/webos-ndk/downloads/$engine" -e WITHOUT_PERMISSIONS="${WITHOUT_PERMISSIONS:-}" \
  -w /everyfin/apps/client "$webos_image" bash -euc '
    flutter=$1; shift
    "$flutter" pub get --enforce-lockfile
    "$flutter" build webos --no-pub --release --target lib/main_webos.dart "$@"
    if [[ $WITHOUT_PERMISSIONS == yes ]]; then
      # The kit always writes the list, if need be an empty one.
      app=$(dirname "$(find build/webos -path "*/data/usr/palm/applications/*/appinfo.json")")
      sed -i -E "s/,\"requiredACG\":\[[^]]*\]//" "$app/appinfo.json"
      ares-package --no-minify "$app" -o "$(dirname "$(find build/webos -name "*.ipk")")"
    fi' build "$flutter_webos" "$@"
check_without_google "$copy/apps/client/build/webos"
folder=$root/apps/client/build/webos
rm -rf "$folder"
mkdir -p "$folder"
find "$copy/apps/client/build/webos" -name '*.ipk' -exec cp {} "$folder/" \;
ls -l "$folder"
