#!/usr/bin/env bash
# Tries the try-out of the site in a browser: the app of tool/build_web.sh with the Jellyfin that is only pretended, by itself and
# in the TV of the start page. Nothing is seen or heard, and no server is needed.
#   tool/test_try.sh [<pattern>]
# BROWSER is one that plays H.264 and AAC, by itself the one that is installed, and WEB_FILES another folder with a built app.
# The pattern picks checks by their names.
set -euo pipefail
source "$(dirname "$0")/env.sh"
mkdir -p "$root/.toolchain"
work=$(mktemp -d -p "${TMPDIR:-$root/.toolchain}")
trap 'rm -rf "$work"' EXIT
mkdir "$work/site"
find "$root/site/public" -mindepth 1 -maxdepth 1 ! -name try -exec ln -s {} "$work/site" \;
python3 "$root/tool/build_try.py" "${WEB_FILES:-$root/apps/client/build/web}" "$work/site/try"
export TRY_SITE=$work/site TRY_BROWSER=${BROWSER:-$(command -v google-chrome chromium chromium-browser | head -1)}
# Node.js 20 has what speaks with the browser only when it is asked for that.
line=$(node -e 'globalThis.WebSocket || console.log("--experimental-websocket")')
reports=(--test-reporter=spec --test-reporter-destination=stdout)
[ -z "${GITHUB_ACTIONS:-}" ] || reports+=("--test-reporter=$root/tool/cast_page/annotate.mjs" --test-reporter-destination=stdout)
TMPDIR=$work node $line --test "${reports[@]}" ${1:+--test-name-pattern="$1"} "$root"/tool/try_page/{walk,home}.mjs
