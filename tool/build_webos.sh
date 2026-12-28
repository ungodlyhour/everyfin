#!/usr/bin/env bash
# Builds the app for LG TVs, in a container, with nothing of LG's in it: Flutter's own engine and Sony's window code, both made from
# source by tool/setup.sh webos. It opens from webOS 5 on. It lands in apps/client/build/webos.
# FOR_WEBOS_4=yes takes the engine for TVs from webOS 4 on, which FOR_WEBOS_4=yes tool/toolchain/webos_engine.sh makes. Nobody has tried it
# on a TV yet.
#   tool/build_webos.sh [--target <file in apps/client>] [--dart-define=<name>=<value>]...
# DEV_BRIDGE=http://<pc>:8787 builds the development version: a separate app beside the real one, with settings of its own,
# that reports to tool/device/bridge.py and writes into a log on the TV. APP_SUFFIX=rig names another one, also without that.
# WINDOW_SIZE=3840x2160 asks for a window of that size instead of 1920x1080, to see on a TV what that brings and costs.
# WITHOUT_PERMISSIONS=yes leaves out the list of what the app may ask the TV. With one, a TV with webOS 26 holds the app to it, and
# without it that TV says what it would answer to anybody.
# FILMS_BY_SERVICE=yes has the media service of the TV play everything, as on TVs from before webOS 26, whatever TV it is. Only for an
# app beside the real one. A TV with webOS 26 needs WITHOUT_PERMISSIONS=yes as well for that: LG has no permission for this service.
# WITH_FILES=<folder> puts the files in it beside the program.
# PACKAGE_FOLDER=<folder> takes the place of apps/client/build/webos, and like that one it is emptied first.
# WITH_LG_KIT=yes builds it as before, with the kit and the engine of LG, see tool/toolchain/webos_lg_kit.sh. That stays until a package
# without them was seen on a real TV.
set -euo pipefail
[ "${WITH_LG_KIT:-}" != yes ] || exec "$(dirname "$0")/toolchain/webos_lg_kit.sh" "$@"
source "$(dirname "$0")/env.sh"
made=$webos_engine_root
[ -d "$made/engine" ] && [ -x "$flutter" ] || { echo "$made has no engine, or there is no Flutter. tool/setup.sh webos brings both."; exit 1; }
target=lib/main_webos.dart
defines=()
[ -z "${DEV_BRIDGE:-}" ] || defines+=("DEV_BRIDGE=$DEV_BRIDGE")
[[ ${FOR_SHOPS:-} != yes ]] || defines+=("FOR_SHOPS=yes")
[[ ${FILMS_BY_SERVICE:-} != yes ]] || defines+=("FILMS_BY_SERVICE=yes")
while (($#)); do
  case $1 in
    --target) target=$2; shift 2 ;;
    --dart-define=*) defines+=("${1#*=}"); shift ;;
    *) echo "Nobody knows $1"; exit 1 ;;
  esac
done
# The program around the app, in case something about it has changed.
"$root/tool/toolchain/webos_engine.sh" program

copy=$root/.toolchain/webos
folder=${PACKAGE_FOLDER:-$root/apps/client/build/webos}
suffix=${APP_SUFFIX:-${DEV_BRIDGE:+dev}}
[[ ${FILMS_BY_SERVICE:-} != yes || $suffix ]] || { echo "FILMS_BY_SERVICE=yes is for an app beside the real one: name it with APP_SUFFIX"; exit 1; }
copy_code "$copy"
rm -rf "$folder" "$copy/package"
mkdir -p "$folder" "$copy/package"/{assets,app/lib,app/data}
app=$copy/package/app
info=$app/appinfo.json
cp "$root"/apps/client/webos/meta/{appinfo.json,icon.png,largeIcon.png,start.png} "$app/"
if [[ -n $suffix ]]; then
  sed -i -E "s/(\"id\": \"[^\"]+)/\1.$suffix/; s/(\"title\": \"[^\"]+)/\1 ($suffix)/" "$info"
fi
[ -z "${WINDOW_SIZE:-}" ] || sed -i -E "s/(\"resolution\": \")[^\"]+/\1$WINDOW_SIZE/" "$info"
[[ ${WITHOUT_PERMISSIONS:-} != yes ]] || python3 -c '
import json, sys
info = json.load(open(sys.argv[1]))
del info["requiredACG"]
json.dump(info, open(sys.argv[1], "w"), indent=2)' "$info"
[ -z "${WITH_FILES:-}" ] || find "$WITH_FILES" -maxdepth 1 -type f -exec cp {} "$app/" \;
cp "$made/program/everyfin" "$app/"
cp "$made/engine/libflutter_engine.so" "$app/lib/"
cp "$made/engine/icudtl.dat" "$app/data/"

# As Flutter wants to have them, in one line.
coded=$(for define in "${defines[@]}"; do printf '%s' "$define" | base64 -w 0; echo; done | paste -sd,)
# Docker refuses more than there are.
cpus=$(($(nproc) < 6 ? $(nproc) : 6))
docker run --rm --user "$(id -u):$(id -g)" --memory "${BUILD_MEMORY:-8g}" --cpus "${BUILD_CPUS:-$cpus}" \
  -v "$copy:/everyfin" -v "$OFFICIAL_FLUTTER_ROOT:$OFFICIAL_FLUTTER_ROOT" -v "$PUB_CACHE:$PUB_CACHE" -v "$made/engine:/engine:ro" \
  -e HOME=/tmp -e PUB_CACHE="$PUB_CACHE" -e FLUTTER_SUPPRESS_ANALYTICS=true -e TARGET="$target" -e DEFINES="$coded" \
  -w /everyfin/apps/client "$webos_image" bash -euc '
    flutter=$1
    "$flutter" pub get --enforce-lockfile
    # Here lies one folder for each app that was ever built, and none says of which.
    rm -rf .dart_tool/flutter_build
    # Flutter has no word for a TV of LG. What it makes for Linux is the same, but for the code of the app itself.
    "$flutter" assemble --no-version-check --output=/everyfin/package/assets -dTargetPlatform=linux-x64 -dBuildMode=release \
      -dTargetFile="$TARGET" -dTreeShakeIcons=true -dTrackWidgetCreation=false ${DEFINES:+--DartDefines="$DEFINES"} \
      release_bundle_linux-x64_assets
    # The TV hands floating numbers over as whole ones, and without the last word this does not.
    /engine/gen_snapshot --deterministic --snapshot_kind=app-aot-elf --strip --no-sim-use-hardfp \
      --elf=/everyfin/package/app/lib/libapp.so .dart_tool/flutter_build/*/app.dill
    cp -r /everyfin/package/assets/flutter_assets /everyfin/package/app/data/
    ares-package --no-minify /everyfin/package/app -o /everyfin/package' build "$flutter"
# It has what it always had, may ask the TV what it always could, and there is nothing of LG's in it.
list=$root/tool/toolchain/package_webos.txt
if [[ -z $suffix${WITH_FILES:-}${WITHOUT_PERMISSIONS:-} ]]; then
  content=$("$root/tool/webos_package.py" "$copy"/package/*.ipk) || { echo "$content"; exit 1; }
  if ! diff "$list" <(echo "$content"); then
    echo "What is above is missing in the package (<) or new (>). $list says what belongs in there"
    exit 1
  fi
fi
check_for_shops "$app"
check_without_google "$app"
cp "$copy"/package/*.ipk "$folder/"
ls -l "$folder"
