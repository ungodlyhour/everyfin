#!/usr/bin/env bash
# Builds the packages that other people install, from what is on GitHub and nothing else: tool/release.sh [commit] [part]
# The version is the one in the manifest. They land in .toolchain/release: everyfin-<version>.tpk for Samsung TVs,
# everyfin-<version>-x86_64.AppImage for Linux, and with ANDROID_KEYS, which tool/build_android.sh explains,
# everyfin-<version>.apk for Android and everyfin-<version>-video.apk, an app of its own for the screen of a car, see docs/car.md.
# everyfin-<version>-car.apk is the usual app once more, for whoever had both in one up to 0.5.0. newest.json beside
# them is what the app reads to find out about a new version, see tool/describe_release.py. everyfin-<version>-jellyfin.zip and
# manifest.json are for servers, see tool/build_plugin.sh. They land in the folder "unpublished" as long as isPluginPublished in
# constants.dart is false. everyfin-<version>.ipk is for LG TVs, and webos.json tells their Homebrew Channel about it, see
# tool/describe_webos.py. The part "plugin" is the two for servers alone, "webos" the two for LG TVs, and "packages" all the rest.
# Publishing is a step of its own: .github/workflows/release.yml.
set -euo pipefail
source "$(dirname "$0")/env.sh"
commit=${1:-origin/main}
part=${2:-all}
needs() { [ "$part" = all ] || [ "$part" = "$1" ]; }
folder=$root/.toolchain/release
export FLUTTER_TIZEN_ROOT OFFICIAL_FLUTTER_ROOT
export TIZEN_IMAGE=$tizen_image LINUX_IMAGE=$linux_image PLAYER_IMAGE=$player_image ANDROID_IMAGE=$android_image DOLBY_VISION_IMAGE=$dolby_vision_image
export PLUGIN_IMAGE=$plugin_image WEB_LETTERS=$web_letters HLS=$hls WEBOS_IMAGE=$webos_image WEBOS_ENGINE_ROOT=$webos_engine_root
unset DEV_BRIDGE FOR_SHOPS ANDROID_UPLOAD_KEYS GOOGLE_CAST CAR_SCREEN WEB PLUGIN_VERSION PLUGIN_BUILD PLUGIN_FEATURES
unset APP_SUFFIX WINDOW_SIZE WITHOUT_PERMISSIONS WITH_FILES PACKAGE_FOLDER WITH_LG_KIT

rm -rf "$folder"
git clone --quiet --shared --no-checkout "$root" "$folder/code"
git -C "$folder/code" checkout --quiet --detach "$(git -C "$root" rev-parse "$commit")"
version=$(sed -nE 's/.*<manifest .* version="([^"]+)".*/\1/p' "$folder/code/apps/client/tizen/tizen-manifest.xml")
grep -q "^version: $version$" "$folder/code/apps/client/pubspec.yaml" || { echo "The manifest and pubspec.yaml have different versions"; exit 1; }

# Nothing from the PC it was built on belongs in there. Prints what is inside.
open_package() {
  local package=$1 opened=$folder/opened
  rm -rf "$opened"
  if [[ $package == *.AppImage ]]; then
    (cd "$folder" && "$package" --appimage-extract >/dev/null && mv squashfs-root "$opened")
  elif [[ $package == *.ipk ]]; then
    mkdir "$opened" && ar p "$package" data.tar.gz | tar -xz -C "$opened"
  else
    mkdir "$opened" && unzip -q "$package" -d "$opened"
  fi
  local home wide
  # Their folder and not their name, because at GitHub that is "runner", as are parts of other people's code.
  home=$(getent passwd "$(id -u)" | cut -d: -f6)
  wide=$(sed "s/./&\\\\x00/g" <<<"$home/")
  if grep -rlaE "$home/|$root|$FLUTTER_TIZEN_ROOT|$OFFICIAL_FLUTTER_ROOT|192\.168\.[0-9]+\.[0-9]+" "$opened" >&2 || grep -rlaP "$wide" "$opened" >&2; then
    echo "The files above name this PC or its network" >&2
    return 1
  fi
  (cd "$opened" && find . -type f -printf '%P\n')
}

# The package has what it always had, and nothing that is meant for another device.
check_content() {
  local list=tool/toolchain/$1
  if ! diff "$folder/code/$list" <(LC_ALL=C sort <<<"$2"); then
    echo "What is above is missing in the package (<) or new (>). $list says what belongs in there"
    exit 1
  fi
}

if needs plugin; then
  "$folder/code/tool/build_plugin.sh"
  package=$folder/everyfin-$version-jellyfin.zip
  cp "$folder/code/plugin/build/"{"$(basename "$package")",manifest.json} "$folder"
  # Without the checksums in the names, and without what lies there packed as well. What every copy of the app has is on the other
  # lists, and tool/setup.sh has looked at the letters.
  content=$(open_package "$package" | sed -E '/\.(br|gz)$/d; s/\.[0-9a-f]{16}([./])/.*\1/; s#(/assets/(assets|fonts|shaders)|web/letters\.\*)/.*#\1/#' | sort -u)
  check_content plugin.txt "$content"
  sha256sum "$package"
  # The app speaks of it by the same constant. Without it, neither the files of the release nor its page have anything of the plugin.
  if ! grep -qx 'const isPluginPublished = true;' "$folder/code/packages/core/lib/src/constants.dart"; then
    mkdir "$folder/unpublished"
    mv "$package" "$folder/manifest.json" "$folder/unpublished"
    echo "The plugin is not part of this release, because constants.dart says so. It is in $folder/unpublished, to be tried"
  fi
fi
if needs webos; then
  # It looks at what is in there by itself.
  "$folder/code/tool/build_webos.sh"
  package=$folder/everyfin-$version.ipk
  cp "$folder"/code/apps/client/build/webos/*.ipk "$package"
  open_package "$package" >/dev/null
  "$folder/code/tool/describe_webos.py" "$package" >"$folder/webos.json"
  sha256sum "$package"
fi
needs packages || exit 0

PLACE=/build/everyfin "$folder/code/tool/build_tizen.sh"
package=$folder/everyfin-$version.tpk
cp "$folder"/code/apps/client/build/tizen/tpk/*.tpk "$package"

content=$(open_package "$package")
check_without_google "$folder/opened"
check_content package.txt "$content"
sha256sum "$package"

"$folder/code/tool/build_linux.sh"
package=$folder/everyfin-$version-x86_64.AppImage
cp "$folder/code/apps/client/build/linux/$(basename "$package")" "$package"
content=$(open_package "$package")
check_content package_linux.txt "$content"
sha256sum "$package"

if [ -z "${ANDROID_KEYS:-}" ]; then
  echo "Nothing for Android, because ANDROID_KEYS is not set"
  "$folder/code/tool/describe_release.py" "$folder" "$version"
  exit
fi
# Puts the file $1 into the release as $2, and says in $content what is in it.
take_android() {
  local package=$folder/$2
  cp "$folder/code/apps/client/build/android/$1" "$package"
  # Android's tools choose the names in these two folders.
  content=$(open_package "$package" | grep -vE '^(META-INF|res)/')
  sha256sum "$package"
}

# What a program of Android's says about the file $1.
ask_android() {
  local file=$1; shift
  docker run --rm -v "$folder/$file:/app.apk:ro" "$android_image" bash -c '"$ANDROID_HOME"/build-tools/*/"$@" /app.apk' ask "$@"
}

# What Android's tools make by the manifest: they leave out code and pictures that it does not name.
by_manifest='classes\.dex|resources\.arsc|assets/dexopt/.*|res/.*'

# Everything that makes the file $1 what it is, in lines: who signed it, all of its manifest, and the checksum of every other
# file but those whose names are like $2, if there are any. Numbers of pictures and lines are left out, because they change with
# every picture and line that is added.
describe_android() {
  ask_android "$1" apksigner verify --print-certs
  ask_android "$1" aapt2 dump xmltree --file AndroidManifest.xml |
    sed -E 's/^ +//; s/ \((line=[0-9]+|Raw: ".*")\)$//; s#http://schemas.android.com/apk/res/android:##; s/\(0x[0-9a-f]+\)//; s/=@0x[0-9a-f]+$/=@/'
  unzip -v "$folder/$1" | awk '$8 { print $7, $8 }' | grep -vE " (AndroidManifest\.xml${2:+|$2})\$"
}

# The file $1 is the usual one, but for what is on the list $2 and for other files whose names are like $3.
check_difference() {
  local difference
  describe_android "everyfin-$version.apk" "${3:-}" >"$folder/usual.txt"
  describe_android "$1" "${3:-}" >"$folder/other.txt"
  difference=$(diff --old-line-format='-%L' --new-line-format='+%L' --unchanged-line-format= "$folder"/{usual,other}.txt || [[ $? == 1 ]])
  check_content "$2" "$difference"
}

"$folder/code/tool/build_android.sh"
take_android everyfin.apk "everyfin-$version.apk"
# Libraries bring permissions along, so those count as well.
permissions=$(ask_android "everyfin-$version.apk" aapt2 dump permissions | sed -nE "s/^uses-permission[^:]*: name='([^']+)'.*/\1/p")
check_content package_android.txt "$content"$'\n'"$permissions"
# Everything is there from the build before, apart from the manifest. So that is all that the others may differ in, and only by what
# they are for. Whatever holds for one holds for the others then.
CAR_SCREEN=former "$folder/code/tool/build_android.sh"
take_android everyfin-former-car.apk "everyfin-$version-car.apk"
check_difference "everyfin-$version-car.apk" former_car.txt
CAR_SCREEN=yes "$folder/code/tool/build_android.sh"
take_android everyfin-car.apk "everyfin-$version-video.apk"
check_difference "everyfin-$version-video.apk" car_app.txt "$by_manifest"
"$folder/code/tool/describe_release.py" "$folder" "$version"
