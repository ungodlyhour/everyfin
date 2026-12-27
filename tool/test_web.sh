#!/usr/bin/env bash
# Tries the app of tool/build_web.sh in a browser, with real servers. Nothing is seen or heard.
#   tool/test_web.sh <server.json>...
# The files are those that tool/test_server/start.py writes. BROWSER is one that plays H.264 and AAC, by itself the one that
# is installed, and WEB_FILES another folder with a built app. ONLY picks checks by their names.
set -euo pipefail
source "$(dirname "$0")/env.sh"
mkdir -p "$root/.toolchain"
work=$(mktemp -d -p "${TMPDIR:-$root/.toolchain}")
trap 'rm -rf "$work"' EXIT
export WEB_FILES=${WEB_FILES:-$root/apps/client/build/web} WEB_SERVERS=$(IFS=:; echo "$*")
# The Chromium of some systems, such as the one GitHub has, plays neither. Google's always does.
export WEB_BROWSER=${BROWSER:-$(command -v google-chrome chromium chromium-browser | head -1)}
# Node.js 20 has what speaks with the browser only when it is asked for that.
line=$(node -e 'globalThis.WebSocket || console.log("--experimental-websocket")')
reports=(--test-reporter=spec --test-reporter-destination=stdout)
[ -z "${GITHUB_ACTIONS:-}" ] || reports+=("--test-reporter=$root/tool/cast_page/annotate.mjs" --test-reporter-destination=stdout)
TMPDIR=$work node $line --test "${reports[@]}" ${ONLY:+--test-name-pattern="$ONLY"} "$root/tool/web_page/walk.mjs"
