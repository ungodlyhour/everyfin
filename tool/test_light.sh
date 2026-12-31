#!/usr/bin/env bash
# A pre-built folder also works inside a container with only Node and Chromium.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$root"
if [ -z "${LIGHT_BUILD:-}" ]; then
  MEASURE= tool/build_light.sh
  "${DART:-$dart}" apps/light/test/remote_test.dart
  export LIGHT_BUILD=apps/light/build/Everyfin
fi
export BROWSER=${BROWSER:-$(command -v google-chrome chromium chromium-browser | head -1)}
line=$(node -e 'globalThis.WebSocket || console.log("--experimental-websocket")')
# Each has a browser and a server of its own.
node $line apps/light/test/find.mjs &
find=$!
node $line apps/light/test/watch_pages.mjs &
watch=$!
node $line apps/light/test/entry.mjs &
entry=$!
node $line apps/light/test/simple.mjs &
simple=$!
node $line apps/light/test/simple_states.mjs &
simple_states=$!
node $line apps/light/test/simple_watch.mjs &
simple_watch=$!
node $line apps/light/test/simple_afar.mjs &
simple_afar=$!
node $line apps/light/test/care.mjs &
care=$!
node $line apps/light/test/photos.mjs &
photos=$!
status=0
node $line apps/light/test/pages.mjs || status=$?
wait "$find" || status=$?
wait "$watch" || status=$?
wait "$entry" || status=$?
wait "$simple" || status=$?
wait "$simple_states" || status=$?
wait "$simple_watch" || status=$?
wait "$simple_afar" || status=$?
wait "$care" || status=$?
wait "$photos" || status=$?
exit "$status"
