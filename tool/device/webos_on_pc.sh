#!/usr/bin/env bash
# Runs the package for an LG TV on this PC, without a TV and without a window: tool/device/webos_on_pc.sh <package> <step>...
# It shows what the app and the program around it do, not what a TV does: the TV around them is pretended. Films play by the clock,
# without a picture or sound: in pictures there is green where the TV would show them. Where it is known what a TV does not take, this one
# does not either: an arrow without a picture ends the app, and a service that no TV has refuses.
# What was written down and the pictures land in .toolchain/webos_on_pc. The address of a film is not in there, as
# it can let somebody in. Steps:
#   back ok up down left right red green yellow blue channelup channeldown guide play pause stop rewind forward 0 to 9
#                     a button of the remote. Any other number is the code of one
#   hold:<button>     the same button for two seconds. down:<button> and up:<button> are the beginning and the end of that
#   idle:<seconds>    writes down how often the app wakes up while nothing happens
#   move:"<x> <y>", click, wheel:<steps>    the pointer of the remote
#   type:<text>       from the keyboard on the screen, once a text field has asked for it
#   hide, show        another app in front, which has the buttons then, and back
#   again             the app is started while it runs. The TV only tells it so: behind another app it has to show itself
#   close, start      the TV closes the app, somebody starts it again
#   end               the TV ends the app by a signal, without a word before. It says that it freezes when a film outlives its window
#                     or its plane
#   film:"<rules>"    what is in the next film and how the TV behaves, as described in apps/client/test/stand_ins/ndl_media.cc
#   bus:"<method> <json>"   an answer of the TV to what the app asked on its bus
#   wait:<seconds>, shot:<name>             it takes about 8 seconds until the first page is there
# What the services of the TV answer is in tool/device/webos_on_pc/answers.txt. Without an answer a service is there and silent.
# ANSWERS=<file> takes another one, for another TV. OLD_TV=yes is one with webOS 5, whose library for films lacks what later ones have.
# WEBOS=4 is a TV of 2018 or 2019: with the libraries of that time, a plane for films instead of windows, and a kernel that does not know what
# came later. What its services answer is guessed. The package needs to be built with FOR_WEBOS_4=yes for it, and it has no REAL_FILMS.
# REAL_FILMS=yes has mpv decode the films, without showing them, so that they end and fail as they are. The rules count for nothing then.
# NETWORK=<network of docker> lets the app reach a test server. Otherwise it has none. KEEP=yes goes on with the data of the
# last time. PARAMETERS='{"switches":{"enable-impeller":true}}' starts the app with these. WAYLAND_DEBUG=1 writes down all that the app and
# the window system say. PATIENCE=<seconds> is how long the app has for each button, otherwise 2.5: more while the PC is busy.
# NO_WINDOW=yes has no window for the app.
# TV_KEEPS_LOG=yes shows nothing of what goes to the log of the TV, as on one from a shop.
# For example: tool/build_webos.sh, then tool/device/webos_on_pc.sh apps/client/build/webos/*.ipk wait:10 shot:first back shot:asks
set -euo pipefail
source "$(dirname "$0")/../env.sh"
package=$(realpath "$1"); shift
folder=$root/.toolchain/webos_on_pc
data=$folder/data
# By its number: from another copy of the code somebody may make another one of this name meanwhile.
tv=tv answers=answers.txt
kit=()
[[ ${WEBOS:-} != 4 || ${REAL_FILMS:-} != yes ]] || { echo "WEBOS=4 has no mpv for REAL_FILMS"; exit 1; }
[ "${WEBOS:-}" != 4 ] || tv=webos4 answers=answers_webos_4.txt kit=(-v "$webos_engine_root/kit:/made/kit:ro")
image=$(docker build --quiet --target $tv -t "everyfin-webos-on-pc${WEBOS:+-$WEBOS}" "$root/tool/device/webos_on_pc")
[ -n "${KEEP:-}" ] || rm -rf "$data"
rm -rf "$folder/app" "$folder/out" "$data/log"
mkdir -p "$folder"/{app,out} "$data"
(cd "$folder/app" && ar x "$package" && tar -xzf data.tar.gz)
app=$(echo "$folder"/app/usr/palm/applications/*)
docker run --rm "${kit[@]}" --user "$(id -u):$(id -g)" --memory "${BUILD_MEMORY:-6g}" --cpus "${BUILD_CPUS:-4}" --network "${NETWORK:-none}" \
  --tmpfs /run:mode=1777 -v "$folder/app:/app" -v "$data:/app/${app#"$folder/app/"}/appdata" -v "$folder/out:/out" \
  -v "$root/apps/client/test/stand_ins:/stand_ins:ro" -v "$root/apps/client/webos/ndl:/ndl:ro" \
  -v "$(realpath "${ANSWERS:-$root/tool/device/webos_on_pc/$answers}"):/code/answers.txt:ro" \
  -e WAYLAND_DEBUG -e PATIENCE -e PARAMETERS -e REAL_FILMS -e TV_KEEPS_LOG -e OLD_TV -e NO_WINDOW -e WEBOS "$image" bash /code/run.sh "$@"
# A development build writes into a file of its own, as it does on a TV, and keeps the one from before.
for log in "$data"/log/*.before "$data"/log/*; do
  [ ! -f "$log" ] || { cat "$log" >>"$folder/out/app.log"; rm "$log"; }
done
grep -aE "^(\[flutter[^]]*\] )?flutter: |^The (app|program) |\[bus\] .*not pretended" "$folder/out/app.log" || true
ls "$folder"/out/*.png 2>/dev/null || true
