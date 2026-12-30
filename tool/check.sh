#!/usr/bin/env bash
# Everything that has to be green: format, analysis, tests, and generated code that matches its source.
# The TV app is built with another Flutter than the rest, so analysis and the client's tests run with both.
# tool/check.sh <name>... does only the parts of these names, such as test-core. With a - before the names it does all others.
set -uo pipefail
source "$(dirname "$0")/env.sh"
mkdir -p "$root/.toolchain"
logs=$(mktemp -d -p "$root/.toolchain")
trap 'rm -rf "$logs"' EXIT
declare -A jobs
skipped=
# On a machine with few processors they take turns. Some tests wait for real time, and fail where all of it is taken.
places=$((($(nproc) + 3) / 4))

only=" $* "
known=" "
is_wanted() {
  case $only in
    "  ") true ;;
    " -"*) [[ $only != *" -$1 "* ]] ;;
    *) [[ $only == *" $1 "* ]] ;;
  esac
}
run() {
  local name=$1; shift
  known+="$name "
  is_wanted "$name" || return 0
  while (($(jobs -rp | wc -l) >= places)); do sleep 0.1; done
  "$@" >"$logs/$name" 2>&1 &
  jobs[$name]=$!
}

# The packages as the lock files have them, from what is here already. tool/setup.sh fetches what is not.
get_packages() {
  local code=$1 dart=$2 flutter=$3
  for package in packages/jellyfin_api packages/core packages/cast apps/light; do
    (cd "$code/$package" && "$dart" pub get --offline --enforce-lockfile) || return 1
  done
  (cd "$code/apps/client" && "$flutter" pub get --offline --enforce-lockfile)
}

generated() {
  cd "$root/packages/jellyfin_api" && cp lib/src/*.g.dart "$logs/" && "$dart" run tool/generate.dart || return 1
  for file in lib/src/*.g.dart; do cmp "$file" "$logs/$(basename "$file")" || return 1; done
}

browser_gamepads() {
  command -v node >/dev/null || { echo "the Gamepad API, as Node.js is missing."; return 77; }
  cd "$root/apps/client" && "$dart" compile js -o "$logs/gamepads.js" test/browser_gamepads.dart &&
    node -e 'globalThis.self = globalThis; require(process.argv[1])' "$logs/gamepads.js"
}

get_packages "$root" "$dart" "$flutter_tizen" >"$logs/packages.log" 2>&1 || { cat "$logs/packages.log"; echo "FAIL packages differ from the lock files, or are missing"; exit 1; }
generated >"$logs/generated.log" 2>&1 || { cat "$logs/generated.log"; echo "FAIL generated code was out of date"; exit 1; }
# The two longest come first, so that the others fill the time beside them.
run test-client bash -c "cd '$root/apps/client' && '$flutter_tizen' test --no-pub"
if [ -x "$flutter" ]; then
  copy=$root/.toolchain/check
  official_dart=$OFFICIAL_FLUTTER_ROOT/bin/cache/dart-sdk/bin/dart
  # The simple home page tests use the sample library, and its pictures when taking screenshots.
  if copy_code "$copy" && rsync -aR "$root"/./site/try/{library.json,pictures} "$copy/" &&
    get_packages "$copy" "$official_dart" "$flutter" >"$logs/copy.log" 2>&1; then
    # Far from Greenwich, where the other run may well be.
    run "test-client-$flutter_version" bash -c "cd '$copy/apps/client' && TZ=America/Los_Angeles '$flutter' test --no-pub"
    run "analyze-$flutter_version" "$official_dart" analyze "$copy/packages" "$copy/apps"
  else
    run "packages-$flutter_version" bash -c "cat '$logs/copy.log'; false"
  fi
else
  skipped="analysis and tests of the client with Flutter $flutter_version, which is not in $OFFICIAL_FLUTTER_ROOT. tool/setup.sh fetches it."
fi
# LG's Flutter is older than both and lacks some of what they have. Its compiler finds that, and so does its analysis.
webos_flutter=$FLUTTER_WEBOS_ROOT/flutter/bin/flutter
if [ -x "$webos_flutter" ]; then
  webos_copy=$root/.toolchain/check-webos
  webos_dart=$FLUTTER_WEBOS_ROOT/flutter/bin/cache/dart-sdk/bin/dart
  if copy_code "$webos_copy" && cp "$root/apps/client/webos/pubspec.lock" "$webos_copy/apps/client/" &&
    get_packages "$webos_copy" "$webos_dart" "$webos_flutter" >"$logs/copy-webos.log" 2>&1; then
    run analyze-webos "$webos_dart" analyze "$webos_copy/packages" "$webos_copy/apps/client/lib"
  else
    run packages-webos bash -c "cat '$logs/copy-webos.log'; false"
  fi
else
  skipped="${skipped:+$skipped
SKIP }analysis with LG's Flutter, which is not in $FLUTTER_WEBOS_ROOT. WITH_LG_KIT=yes tool/setup.sh webos fetches it."
fi
# The one for the first TVs with webOS 26 is too old for what the packages are tested with, and only builds the client.
older_flutter=$OLDER_FLUTTER_WEBOS_ROOT/flutter/bin/flutter
if [ -x "$older_flutter" ]; then
  older_copy=$root/.toolchain/check-webos-older
  copy_code "$older_copy" && "$root/tool/toolchain/webos_older_flutter.sh" "$older_copy/apps/client" &&
    run analyze-webos-older bash -c "cd '$older_copy/apps/client' && '$older_flutter' pub get --offline --enforce-lockfile &&
      '$OLDER_FLUTTER_WEBOS_ROOT/flutter/bin/cache/dart-sdk/bin/dart' analyze lib"
else
  skipped="${skipped:+$skipped
SKIP }analysis with LG's older Flutter, which is not in $OLDER_FLUTTER_WEBOS_ROOT. WITH_LG_KIT=yes WEBOS_NDK_VERSION=11.2.0 tool/setup.sh webos fetches it."
fi
run format "$dart" format --page-width 120 --output none --set-exit-if-changed \
  "$root/packages" "$root/apps/client/lib" "$root/apps/client/test" "$root/apps/light/lib" "$root/apps/light/test" "$root/tool/device"
for package in packages/jellyfin_api packages/core packages/cast apps/client apps/light; do
  run "analyze-${package##*/}" "$dart" analyze "$root/$package"
done
run test-jellyfin_api bash -c "cd '$root/packages/jellyfin_api' && '$dart' test"
run test-core bash -c "cd '$root/packages/core' && '$dart' test"
run test-cast bash -c "cd '$root/packages/cast' && '$dart' test"
run test-light "$dart" "$root/apps/light/test/remote_test.dart"
# The same rules once more as the web app has them, in both of its forms. Numbers, errors and what waits are not quite the same there.
for compiler in dart2wasm dart2js; do
  run "test-$compiler" bash -c "'$root/tool/test_in_browser.sh' $compiler jellyfin_api && '$root/tool/test_in_browser.sh' $compiler core"
done
# TVs draw with Impeller, which makes something else of letters behind the eye.
# Flutter names its cache of compiled tests by the defines. Runs side by side need one each: a compiler that begins with
# a cache half written by another can take all memory.
run test-impeller bash -c "cd '$root/apps/client' && '$flutter_tizen' test --no-pub --enable-impeller --dart-define=TEST_CACHE=impeller test/styled_view_test.dart"
# The app for Android with Google's code for casting, whatever env.sh says of it.
run test-with-google bash -c "cd '$root/apps/client' && '$flutter_tizen' test --no-pub --dart-define=GOOGLE_CAST=yes \
  test/android_hand_test.dart test/host_google_cast_test.dart"
run test-players "$root/tool/test_players.sh"
run test-browser-gamepads browser_gamepads
run test-web-player "$root/tool/test_web_player.sh"
run test-swift "$root/tool/test_swift.sh"
run test-webos-program "$root/tool/test_webos_program.sh"
run test-webos "$root/tool/test_webos.sh"
# Nothing else says when the code has moved on, as nobody builds this way by default.
run webos-lg-kit patch -d "$root" -p1 --dry-run --force --input="$root/tool/toolchain/webos_lg_kit.patch"
# Google's code for casting is in a module of its own, which only the app for Android takes in. The rest of that app, which goes on
# without it where Google Play services are missing, and every other system have none of it, and no other build can ask for it.
run without-google bash -c "! grep -rnE 'com\.google\.(android\.(gms|datatransport)|firebase)|GoogleCast' \
  '$root/apps/client/android/gradle/verification-metadata.xml' '$root'/apps/client/{ios,macos,tvos,apple,linux,windows,tizen,webos,web} \
  '$root'/{packages/cast/lib,plugin} &&
  ! grep -rnE 'com\.google\.android\.(gms\.(cast|common)|datatransport)|play-services|androidx\.mediarouter' '$root'/apps/client/android/{app,*.kts} &&
  ! grep -niE 'google_cast' \$(ls '$root'/tool/build_* | grep -v /build_android.sh)"
# What the compiler for browsers takes, and only fails once somebody uses it.
run web-code python3 "$root/tool/web_code.py"
run test-web-code python3 "$root/tool/web_code_test.py"
run icons python3 "$root/tool/make_icons.py" --check
run test-icons python3 "$root/tool/make_icons_test.py"
run test-pack-web python3 "$root/tool/pack_web_test.py"
run test-build-try python3 "$root/tool/build_try_test.py"
run test-appimage-update python3 "$root/tool/appimage_update_test.py"
run test-release python3 "$root/tool/describe_release_test.py"
run test-google-cast python3 "$root/tool/google_cast_test.py"
run test-build-number python3 "$root/tool/build_number_test.py"
run test-build-on-mac python3 "$root/tool/build_on_mac_test.py"
run test-android-signing python3 "$root/tool/android_signing_test.py"
run test-google-app python3 "$root/tool/google_app_test.py"
run test-apple-app python3 "$root/tool/apple_app_test.py"
run test-apple-signing python3 "$root/tool/apple_signing_test.py"
run test-apple-answer python3 "$root/tool/apple_answer_test.py"
run test-make-apple-keys python3 "$root/tool/make_apple_keys_test.py"
run test-make-mac-certificate python3 "$root/tool/make_mac_certificate_test.py"
run test-notarise python3 "$root/tool/notarise_test.py"
run test-package-lists python3 "$root/tool/package_lists_test.py"
run test-packages python3 "$root/tool/packages_test.py"
run test-windows-package python3 "$root/tool/windows_package_test.py"
run test-tvos-parts python3 "$root/tool/toolchain/tvos_parts_test.py"
run test-webos-package python3 "$root/tool/webos_package_test.py"
run look python3 "$root/tool/look.py" --check
run test-look python3 "$root/tool/look_test.py"
run test-roku python3 "$root/tool/roku_test.py"
run test-describe-webos python3 "$root/tool/describe_webos_test.py"
run test-webos-engine python3 "$root/tool/toolchain/webos_engine_test.py"
run test-site "$root/tool/test_site.sh"
run test-plugin "$root/tool/test_plugin.sh"
run test-plugin-catalogue python3 "$root/tool/describe_plugin_test.py"
run test-tour python3 "$root/tool/device/tour_test.py"
run test-measure-android python3 "$root/tool/device/measure_android_test.py"
run test-measure-ios python3 "$root/tool/device/measure_ios_test.py"
run test-install-ios python3 "$root/tool/device/install_ios_test.py"
# The walk through a Chromecast has no packages of its own.
run analyze-cast-try "$dart" analyze --packages="$root/packages/core/.dart_tool/package_config.json" "$root/tool/device"
run test-cast-try bash -c "cd '$root/packages/core' && '$dart' test ../../tool/device/cast_try_test.dart"

failed=0
for name in "$@"; do
  [[ $known == *" ${name#-} "* ]] || { echo "FAIL no part is called ${name#-}"; failed=1; }
done
for name in $(printf '%s\n' "${!jobs[@]}" | sort); do
  wait "${jobs[$name]}"
  case $? in
    0) echo "ok   $name" ;;
    77) echo "SKIP $(tail -1 "$logs/$name")" ;;
    # On GitHub thousands of tests may have passed after the one that did not.
    *) echo "FAIL $name"; sed -n '/^::group::❌/,/^::endgroup::/p' "$logs/$name" | head -200; tail -40 "$logs/$name"; failed=1 ;;
  esac
done
[ -z "$skipped" ] || echo "SKIP $skipped"
exit $failed
