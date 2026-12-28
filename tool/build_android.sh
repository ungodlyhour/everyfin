#!/usr/bin/env bash
# Builds the app for Android TV, in a container. Extra arguments go to the build.
# One file for devices with 32 and with 64 bits, because hardly anybody knows which of them their TV is. It is twice as large
# as one of them alone would be. TARGETS=android-x64 builds for the emulator on a PC instead.
# DEV_BRIDGE=http://<pc>:8787 builds the development version: a separate app beside the real one, with settings of its own,
# that reports to tool/device/bridge.py. APP_SUFFIX=rig names another one, and does so without the bridge as well.
# ANDROID_KEYS is a folder outside of this repository with the key that every version has to be signed with, or else nobody
# can install the next one over it. In it is key.properties, with storeFile (its name in that folder), storePassword, keyAlias
# and keyPassword. Without it the file is signed with a key that is made here and is good for trying only.
# CAR_SCREEN=yes makes another app, "Everyfin video", which stands beside the usual one: Android Auto has its pages on the screen of a
# car while that is parked. It says that it is a game, so no shop takes it, and people install it by hand. See docs/car.md.
# CAR_SCREEN=former makes the usual app for copies of it that had such pages in them, up to 0.5.0. See src/formerCar.
# FOR_SHOPS=yes makes what goes to a shop, everyfin.aab: a bundle, out of which the shop makes a file for each kind of device. It
# cannot look for new versions or install them, because the shop does that, and Google's takes no app that can. Every other script
# here that builds the app for a system with a shop takes this too. docs/design.md says how to try such a bundle.
# ANDROID_UPLOAD_KEYS is a folder like ANDROID_KEYS with the key for such a bundle, which only tells Google who sends it. Google takes
# that off and signs with the key of the app. tool/toolchain/make_upload_key.py makes it. No bundle is ever signed with ANDROID_KEYS.
# GOOGLE_CAST=yes takes Google's own code for casting along, to try it. Otherwise tool/env.sh decides. See docs/design.md.
# CHECKSUMS=new writes down anew what Gradle may fetch, with checksums. That is needed once another version of Flutter, Gradle
# or a plugin is used, and has to be looked through and committed. With GOOGLE_CAST=yes it is about what that brings along, and
# writes down the licences in there as well.
set -euo pipefail
source "$(dirname "$0")/env.sh"
check_android_keys
suffix=${APP_SUFFIX:-}
if [[ -n ${DEV_BRIDGE:-} ]]; then
  suffix=${suffix:-dev}
  set -- "--dart-define=DEV_BRIDGE=$DEV_BRIDGE" "$@"
fi
name=everyfin${suffix:+-$suffix}
car_screen=no
if [[ ${CAR_SCREEN:-} == yes ]]; then
  car_screen=yes
  name+=-car
elif [[ ${CAR_SCREEN:-} == former ]]; then
  name+=-former-car
fi
kind=apk
made=flutter-apk/app-release.apk
if [[ ${FOR_SHOPS:-} == yes ]]; then
  [[ -z ${CAR_SCREEN:-} ]] || { echo "No shop takes the app for the screen of a car, because it says that it is a game"; exit 1; }
  kind=appbundle
  made=bundle/release/app-release.aab
  set -- --dart-define=FOR_SHOPS=yes "$@"
fi
[[ ${GOOGLE_CAST:-} != yes ]] || name+=-google
[[ $google_cast != yes ]] || set -- --dart-define=GOOGLE_CAST=yes "$@"
# Copies for trying go over each other in any order, so all of them have the same.
number=1000
[[ $suffix ]] || number=$(build_number)
"$root/tool/build_dolby_vision.sh"
copy=$root/.toolchain/android
home=$root/.toolchain/android-home
mkdir -p "$home"
copy_code "$copy"
# Only for the chips that the app itself is for. On any other, Android would find this library alone and take the app for one of its kind.
targets=${TARGETS:-android-arm,android-arm64}
declare -A chips=([android-arm]=armeabi-v7a [android-arm64]=arm64-v8a [android-x64]=x86_64)
library=libdisc_dolby_vision.so
for target in ${targets//,/ }; do
  install -D "$root/.toolchain/dolby_vision/${chips[$target]}/$library" "$copy/apps/client/android/app/src/main/jniLibs/${chips[$target]}/$library"
done
install -D "$root/.toolchain/dolby_vision/pc/$library" "$copy/apps/client/android/app/src/test/library/$library"
checksums=apps/client/android/gradle/verification-metadata.xml
more=apps/client/android/cast/verification-metadata.xml
if [[ $google_cast == yes && ${CHECKSUMS:-} != new ]]; then
  "$root/tool/google_cast.py" add "$copy/$checksums" "$root/$more"
fi
keys=()
# Only one of the two is there, see check_android_keys.
key_folder=${ANDROID_KEYS:-${ANDROID_UPLOAD_KEYS:-}}
if [[ $key_folder ]]; then
  keys=(-v "$(realpath "$key_folder"):/keys:ro" -e ANDROID_KEYS=/keys)
fi
# What Gradle fetches, and the key for trying, stay for the next time.
docker run --rm --user "$(id -u):$(id -g)" \
  -v "$copy:/everyfin" -v "$OFFICIAL_FLUTTER_ROOT:$OFFICIAL_FLUTTER_ROOT" -v "$PUB_CACHE:$PUB_CACHE" -v "$home:/home/builder" \
  -e HOME=/home/builder -e GRADLE_USER_HOME=/home/builder/gradle -e ANDROID_USER_HOME=/home/builder/android \
  -e PUB_CACHE="$PUB_CACHE" -e FLUTTER_SUPPRESS_ANALYTICS=true -e APP_SUFFIX="$suffix" -e GRADLE_OPTS -e CHECKSUMS -e CAR_SCREEN -e FOR_SHOPS \
  -e GOOGLE_CAST="$google_cast" \
  "${keys[@]}" -w /everyfin/apps/client "$android_image" bash -euc '
    flutter=$1; shift
    "$flutter" pub get --enforce-lockfile
    gradle() {
      (cd android && ./gradlew "$@" -Ptarget=lib/main_android.dart -Pflutter.androidSdkRoot="$ANDROID_HOME" \
        -Pflutter.installedNdkVersions="$(ls "$ANDROID_HOME/ndk")")
    }
    if [[ ${CHECKSUMS:-} == new ]]; then
      # Gradle leaves out some of what it has fetched before.
      rm -rf android/gradle/verification-metadata.xml "$GRADLE_USER_HOME/caches"
      "$flutter" "$@" --config-only
      gradle --write-verification-metadata sha256 assembleRelease testReleaseUnitTest \
        -Ptarget-platform=android-arm,android-arm64,android-x64
    fi
    "$flutter" "$@"
    if [[ ${FOR_SHOPS:-} == yes ]]; then
      bundle=build/app/outputs/bundle/release/app-release.aab
      java -jar /opt/bundletool.jar validate --bundle "$bundle" >/dev/null
      java -jar /opt/bundletool.jar dump manifest --bundle "$bundle" >build/manifest.txt
    else
      "$ANDROID_HOME"/build-tools/*/aapt2 dump xmltree --file AndroidManifest.xml build/app/outputs/flutter-apk/app-release.apk >build/manifest.txt
    fi
    # The tests of what is written in Kotlin. Those in Dart need no Android, see tool/check.sh.
    gradle testReleaseUnitTest --quiet' build "$flutter" build "$kind" --no-pub --release --target lib/main_android.dart \
  --target-platform "$targets" --build-number "$number" "$@"
if [[ ${CHECKSUMS:-} == new && $google_cast == yes ]]; then
  "$root/tool/google_cast.py" take "$copy/$checksums" "$root/$checksums" "$root/$more"
  "$root/tool/google_cast.py" licences "$home/gradle" "$root/apps/client/android/cast/src/main/assets/flutter_assets/assets/licences/google_cast.txt"
elif [[ ${CHECKSUMS:-} == new ]]; then
  cp "$copy/$checksums" "$root/$checksums"
fi
built=$copy/apps/client/build
rm -rf "$built/opened"
unzip -q "$built/app/outputs/$made" -d "$built/opened"
check_for_shops "$built/opened"
if [[ $google_cast == yes ]]; then
  grep -rqF --include='*.dex' com.google.android.gms.cast "$built/opened" || { echo "Google's code for casting is not in it"; exit 1; }
else
  check_without_google "$built/opened"
fi
# All kinds of files are built in the same folder. The door for a car, and that it is a game (0), are in one of them alone. That one
# has no lists for a car, or Android Auto may show those and not its pages.
for part in CAR_LAUNCHER 'appCategory[^ =]*="?0\b'; do
  has_part=no
  ! grep -E "$part" "$built/manifest.txt" >/dev/null || has_part=yes
  [[ $has_part == "$car_screen" ]] || { echo "What the screen of a car takes ($part) in it: $has_part, and wanted: $car_screen"; exit 1; }
done
if [[ $car_screen == yes ]] && grep -E 'com.google.android.gms.car.application|MediaBrowserService|MediaLibraryService' "$built/manifest.txt"; then
  echo "The app for the screen of a car has lists for a car"
  exit 1
fi
if [[ $google_cast == yes ]]; then
  "$root/tool/google_cast.py" asleep "$built/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml" \
    "$built/app/outputs/mapping/release/mapping.txt"
fi
if [[ $kind == appbundle ]]; then
  ! grep -F android.hardware.type.automotive "$built/manifest.txt" || { echo "Google's shop takes no app for Android Auto that names cars with Android inside"; exit 1; }
  check_upload_key "$built/app/outputs/$made"
  # It asks for the same as the file on GitHub, apart from the right to put another version in its own place.
  if [[ -z $suffix ]] && ! diff <(grep -i permission "$root/tool/toolchain/package_android.txt" | grep -vE 'INSTALL_PACKAGES|UPDATE_PACKAGES') \
    <(tr '\n' ' ' <"$built/manifest.txt" | grep -oE '<uses-permission [^>]+' | sed -E 's/.*android:name="([^"]+)".*/\1/' | LC_ALL=C sort); then
    echo "What is above is missing in the bundle (<) or new (>). tool/toolchain/package_android.txt says what it may ask for"
    exit 1
  fi
fi
package=$root/apps/client/build/android/$name.${made##*.}
mkdir -p "$(dirname "$package")"
cp "$built/app/outputs/$made" "$package"
ls -l "$package"
