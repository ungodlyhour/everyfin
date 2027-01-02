#!/usr/bin/env bash
# A pre-built folder also works inside a container with only Node and Chromium.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$root"
if [ -z "${LIGHT_BUILD:-}" ]; then
  MEASURE= tool/build_light.sh
  MEASURE=/report tool/build_light.sh
  "${DART:-$dart}" apps/light/test/remote_test.dart
  export LIGHT_BUILD=apps/light/build/Everyfin
fi
export BROWSER=${BROWSER:-$(command -v google-chrome chromium chromium-browser | head -1)}
line=$(node -e 'globalThis.WebSocket || console.log("--experimental-websocket")')
# Each has a browser and a server of its own.
running=()
for test in pages door find watch_pages entry simple simple_states simple_watch simple_afar simple_requests care over later lost photos requests requests_slow offers bar refusals titles titles_late alone menus devices channel_on waiting settings music measure corner known kept current meanwhile lists books time children picks picks_back picks_pages together group_goes_on layers elsewhere; do
  node $line "apps/light/test/$test.mjs" &
  running+=($!)
done
status=0
for test in "${running[@]}"; do wait "$test" || status=$?; done
exit "$status"
