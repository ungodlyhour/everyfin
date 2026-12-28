# Sourced by the other scripts. Everything downloaded lives in .toolchain, outside git.
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# Samsung's Flutter follows the official one by weeks and skips some of its fixes. So the TV app has a version of its own.
flutter_tizen_version=3.50.1-tizen.1.0.1
flutter_tizen_commit=59570348ff13a4ecf664cc63f160fb561a03fef1
flutter_version=3.50.4
flutter_commit=fd84ba6db81a704a5cc59ea539c3ecc244c930b3
# The one for the Apple TV, made for the same Flutter.
flutter_tvos_version=v3.50.4-tvos.1.14.0
flutter_tvos_commit=e985633c63380f6db5794ed18d231449c8d97791
# LG's Flutter is older still. Its compiler comes from LG's NDK: 11.4 for webOS 26, 12.0 for webOS 27.
webos_ndk_version=${WEBOS_NDK_VERSION:-11.4.0}
flutter_webos_version=3.47.9
flutter_webos_commit=01bbcb349cbb89d3e11c03c57c3c301bc8bbb261
flutter_webos_flutter_commit=c197ca5199e9ee5661e865596c9c07294dfab51c
if [ "$webos_ndk_version" = 11.2.0 ]; then
  # The first one for webOS 26. LG has an engine for it only in this Flutter, see tool/toolchain/webos_older_flutter.sh.
  flutter_webos_version=3.38.10
  flutter_webos_commit=950398131830e9bd5dc91e588c3db8f5c42322be
  flutter_webos_flutter_commit=c6f67dede3d4aa1aa7a69dd56a3494a5cde6cc80
fi
# Chromium as Google built it when these versions were made. The first Chromecasts are still at 70.
old_browsers=(
  70:587811:a83baae72d70d4c337c7af6fb190ec3fbb082b94af1e16c5f28390dfd7771612
  90:857949:3f190ac8f610ac676ba23976e616641bc5283b0956b049a2a2a4c522f7647614
)
FLUTTER_TIZEN_ROOT=${FLUTTER_TIZEN_ROOT:-$root/.toolchain/flutter-tizen}
FLUTTER_TVOS_ROOT=${FLUTTER_TVOS_ROOT:-$root/.toolchain/flutter-tvos}
FLUTTER_WEBOS_ROOT=${FLUTTER_WEBOS_ROOT:-$root/.toolchain/flutter-webos}
OLDER_FLUTTER_WEBOS_ROOT=${OLDER_FLUTTER_WEBOS_ROOT:-$root/.toolchain/flutter-webos-older}
[ "$webos_ndk_version" != 11.2.0 ] || FLUTTER_WEBOS_ROOT=$OLDER_FLUTTER_WEBOS_ROOT
WEBOS_NDK_ROOT=${WEBOS_NDK_ROOT:-$root/.toolchain/webos-ndk}
# What tool/toolchain/webos_engine.sh makes.
webos_engine_root=${WEBOS_ENGINE_ROOT:-$root/.toolchain/webos-engine}
# Not FLUTTER_ROOT, which every Flutter takes for the folder it lies in itself.
OFFICIAL_FLUTTER_ROOT=${OFFICIAL_FLUTTER_ROOT:-$root/.toolchain/flutter}
export PUB_CACHE=${PUB_CACHE:-$root/.toolchain/pub-cache} FLUTTER_SUPPRESS_ANALYTICS=true
dart=$FLUTTER_TIZEN_ROOT/flutter/bin/cache/dart-sdk/bin/dart
flutter_tizen=$FLUTTER_TIZEN_ROOT/bin/flutter-tizen
flutter=$OFFICIAL_FLUTTER_ROOT/bin/flutter
flutter_tvos=$FLUTTER_TVOS_ROOT/bin/flutter-tvos
flutter_webos=$FLUTTER_WEBOS_ROOT/bin/flutter-webos
tizen_image=${TIZEN_IMAGE:-tizen-build}
linux_image=${LINUX_IMAGE:-everyfin-linux-build}
player_image=${PLAYER_IMAGE:-everyfin-linux-build-player}
windows_player_image=${WINDOWS_PLAYER_IMAGE:-everyfin-windows-build-player}
android_image=${ANDROID_IMAGE:-everyfin-android-build}
dolby_vision_image=${DOLBY_VISION_IMAGE:-everyfin-android-build-dolby-vision}
webos_image=${WEBOS_IMAGE:-everyfin-webos-build}
plugin_image=${PLUGIN_IMAGE:-everyfin-plugin-build}
# What tool/toolchain/web_letters.py finds for this Flutter.
web_letters=${WEB_LETTERS:-$root/.toolchain/letters}
web_letters_checksum=903f5ffca12a4fa7bed51425c74d2c3ceca19c92a62e3b4a1b5773917a5bda83
# Plays videos that come in pieces where a browser cannot. The checksum is that of the package on npm.
hls=${HLS:-$root/.toolchain/hls}
hls_version=1.7.5
hls_checksum=abcddc768851c45d70afb3edade9b3e5a2307e2d8380232446b0d51073e1a14e

# What Android, Apple and the shops go by to tell which of two builds is newer: the seconds from the beginning of 2026 to the
# newest change in git, and at least one more than the change before it has, because a rebase gives many the same second. So it
# rises by itself with every change, and is the same for everything that is built of one. BUILD_NUMBER hands it on to where
# there is no git.
build_number() {
  local is_shallow
  [ -z "${BUILD_NUMBER:-}" ] || { echo "$BUILD_NUMBER"; return; }
  is_shallow=$(git -C "$root" rev-parse --is-shallow-repository) || return
  [ "$is_shallow" = false ] || { echo "The number of a build needs the whole history: git fetch --unshallow" >&2; return 1; }
  git -C "$root" rev-list --topo-order --reverse --timestamp --parents HEAD | awk '
    {
      number = $1 - 1767225600
      for (i = 3; i <= NF; i++) if (number <= numbers[$i]) number = numbers[$i] + 1
      numbers[$2] = number
    }
    END { print number }'
}

# Ends the build when what it made for shops still looks for new versions, somewhere in the folder $1. See `isForShops` in Dart.
check_for_shops() {
  [ "${FOR_SHOPS:-}" = yes ] || return 0
  ! grep -rlF latest/download/newest.json "$1" || {
    echo "The files above look for new versions by themselves, which no copy for a shop may do"
    exit 1
  }
}

# Ends the build when what it made has the way to Google's code for casting in it, somewhere in the folder $1. That is in no app but
# the one for Android, and nothing else may lead to our own page (3.4.2 of Google's terms), see docs/design.md.
check_without_google() {
  ! grep -rlF -e client/google_cast -e com.google.android.gms.cast "$1" || {
    echo "The files above have code for casting through Google, which is only for the app for Android"
    exit 1
  }
}

# Whether the app for Android has Google's own code for casting in it, see docs/design.md. This is the one place for that. It
# stays off until Google has published our page. Until then GOOGLE_CAST=yes makes a file to try, and tool/release.sh takes none.
google_cast=${GOOGLE_CAST:-no}

# Ends a build before it begins when APPLE_KEYS is there for something that Apple's shop never gets. The keys stay on the Mac
# that they were given to, so no other one builds with them.
check_apple_keys() {
  [ -z "${APPLE_KEYS:-}" ] || { [ "${FOR_SHOPS:-}" = yes ] && [ -z "${DEV_BRIDGE:-}${MAC:-}" ] && [ "${1:-}" != simulator ]; } || {
    echo "APPLE_KEYS is only for what goes to Apple's shop: with FOR_SHOPS=yes, without MAC and DEV_BRIDGE, and not for a simulator"
    exit 1
  }
}

# Ends a build for Android before it begins when it was given the wrong one of the two keys. ANDROID_KEYS has that of the app, which
# signs what people install. A bundle for Google's shop has another one, from ANDROID_UPLOAD_KEYS, that only says who sends it.
check_android_keys() {
  if [ "${FOR_SHOPS:-}" = yes ]; then
    [ -z "${ANDROID_KEYS:-}" ] || {
      echo "ANDROID_KEYS has the key of the app, and no bundle is ever signed with that. Take ANDROID_UPLOAD_KEYS, see docs/design.md"
      exit 1
    }
  elif [ -n "${ANDROID_UPLOAD_KEYS:-}" ]; then
    echo "ANDROID_UPLOAD_KEYS is only for what goes to Google's shop, with FOR_SHOPS=yes"
    exit 1
  elif [ -n "${ANDROID_KEYS:-}" ] && grep -qsx storeFile=upload.jks "$ANDROID_KEYS/key.properties"; then
    # Any other key goes, because people make files for themselves, and releases are tried with a key made for that.
    echo "ANDROID_KEYS has the upload key, see tool/toolchain/make_upload_key.py. Nobody could install what that signs over the app they have"
    exit 1
  fi
}

# Ends the build when the bundle $1 is signed with the key of the app after all, whatever that came from. Android looks for the
# certificate of that key on our site.
check_upload_key() {
  local signer
  signer=$(unzip -p "$1" 'META-INF/*.RSA' | openssl pkcs7 -inform der -print_certs | openssl x509 -noout -fingerprint -sha256) ||
    { echo "Nobody can read who signed $1"; exit 1; }
  case $(grep -oE '([0-9A-F]{2}:){31}[0-9A-F]{2}' "$root/site/public/.well-known/assetlinks.json") in
    "") echo "site/public/.well-known/assetlinks.json does not say which certificate the app has"; exit 1 ;;
    *"${signer#*=}"*) echo "$1 is signed with the key of the app. Google gets it with another one, see docs/design.md"; exit 1 ;;
  esac
}

# Brings the code of the app, as it is right now, into a folder of its own. Every Flutter leaves notes beside the code
# about the packages it found, and two of them in one place take each other's.
copy_code() {
  mkdir -p "$1/plugin"
  rsync -a --delete --exclude-from="$root/.gitignore" "$root"/{apps,packages,third_party,docs} "$1/"
  # What the plugin answers, which tests of the app read.
  rsync -a --delete "$root/plugin/examples" "$1/plugin/"
}

# Brings the same to a folder on the Mac, with the tools that build it there.
send_code() {
  # shellcheck disable=SC2029
  ssh "$MAC" "mkdir -p $(printf %q "$1")/plugin"
  rsync -a --delete --exclude-from="$root/.gitignore" "$root"/{apps,packages,third_party,docs,tool,.gitignore} "$MAC:$1/"
  rsync -a --delete "$root/plugin/examples" "$MAC:$1/plugin/"
}
