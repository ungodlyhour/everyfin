#!/usr/bin/env bash
# Has a real browser play real videos with the player of the web app, and checks that it keeps what
# apps/client/test/players/player_promises.dart promises. Nothing is seen or heard.
#   tool/test_web_player.sh [js]
# With "js" it runs as JavaScript, else as WebAssembly. BROWSER is the path of a Chromium or a Firefox, by itself the one
# that is installed. With BROWSER=none it only says where the page is, for whoever opens that in another one. KIND=mkv has films
# in other files. Needs what tool/build_web.sh needs, and an ffmpeg with x264. FOLDER has a page that was built before.
set -euo pipefail
source "$(dirname "$0")/env.sh"
kind=${KIND:-mp4} videos=$root/.toolchain/test-videos-${KIND:-mp4} query="?kind=${KIND:-mp4}${1:+&$1}"
[ -e "$hls/dist/hls.min.js" ] || { echo "the player of a browser, as hls.js is missing. tool/setup.sh web fetches it."; exit 77; }
# The Chromium of some systems, such as the one GitHub has, plays neither H.264 nor AAC. Google's always does.
browser=${BROWSER:-$(command -v google-chrome chromium chromium-browser | head -1 || true)}
[ "$browser" ] || { echo "the player of a browser, as there is no Chromium. BROWSER has its path."; exit 77; }

if ! cmp -s "$root/tool/make_test_videos.sh" "$videos/made-by"; then
  "$root/tool/make_test_videos.sh" "$videos" "$kind"
  cp "$root/tool/make_test_videos.sh" "$videos/made-by"
fi
page=${FOLDER:-}
if [ -z "$page" ]; then
  copy=$root/.toolchain/web
  copy_code "$copy"
  page=$copy/apps/client/build/players
  (cd "$copy/apps/client" && "$flutter" pub get --enforce-lockfile &&
    "$flutter" build web --no-pub --release --wasm --no-web-resources-cdn --target test/players/web_app.dart --output "$page")
fi

work=$(mktemp -d -p "${TMPDIR:-$root/.toolchain}")
# Parts of a browser write on for a moment after it has gone.
trap 'kill $(jobs -p) 2>/dev/null || true; wait; rm -rf "$work" 2>/dev/null || { sleep 1; rm -rf "$work" || true; }' EXIT
(cd "$root/apps/client" && exec "$OFFICIAL_FLUTTER_ROOT/bin/cache/dart-sdk/bin/dart" test/players/web_door.dart \
  "$page" "$videos" "$hls/dist/hls.min.js") >"$work/said" &
door=$!
until grep -q '^http' "$work/said"; do kill -0 $door; sleep 0.1; done
address=$(head -1 "$work/said")$query
tail -f -n +1 --pid=$door "$work/said" &
words=$!
case $browser in
none) echo "Open $address" ;;
*firefox*)
  # No sound comes out, and it lets a page play before anybody has pressed anything.
  printf 'user_pref("%s", %s);\n' media.volume_scale '"0.0"' media.autoplay.default 0 datareporting.policy.dataSubmissionEnabled false \
    browser.shell.checkDefaultBrowser false webgl.force-enabled true >"$work/user.js"
  "$browser" --headless --no-remote --profile "$work" "$address" >"$work/log" 2>&1 & ;;
*)
  # It puts a socket into the folder for what is thrown away, and the path of one may not be long.
  (cd "$work" && TMPDIR=. exec "$browser" --headless --no-sandbox --mute-audio --no-first-run --use-angle=swiftshader \
    --enable-unsafe-swiftshader --autoplay-policy=no-user-gesture-required --user-data-dir="$work/home" "$address") >"$work/log" 2>&1 & ;;
esac
code=0
wait $door || code=$?
# What it said last may not have been read yet.
wait $words
exit $code
