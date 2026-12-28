#!/usr/bin/env bash
# Builds the app for browsers: tool/build_web.sh. Extra arguments go to the build. It lands in apps/client/build/web: a folder
# that any server can hand out, at any address, and that asks nobody but this server for anything. It needs what
# tool/setup.sh web fetches, and the program brotli.
set -euo pipefail
source "$(dirname "$0")/env.sh"
[ -d "$web_letters" ] || { echo "There are no letters in $web_letters. tool/setup.sh web fetches them"; exit 1; }
[ -d "$hls" ] || { echo "There is no hls.js in $hls. tool/setup.sh web fetches it"; exit 1; }
# Counted before anything is taken, so that what changes from here on counts as not built.
made_of=$("$root/tool/build_try.py" --count app)
copy=$root/.toolchain/web
copy_code "$copy"
cd "$copy/apps/client"
"$flutter" pub get --enforce-lockfile
# As WebAssembly, and as JavaScript for browsers without it. Flutter's own server hands out nothing.
"$flutter" build web --no-pub --release --wasm --no-web-resources-cdn --target lib/main_web.dart "$@"
check_without_google build/web
folder=$root/apps/client/build/web
mkdir -p "$(dirname "$folder")"
"$root/tool/pack_web.py" build/web "$web_letters" "$hls" "$folder" "$made_of"
du -sh --apparent-size "$folder"
