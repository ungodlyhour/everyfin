#!/usr/bin/env bash
# Tries the program around the app for LG TVs on a pretended TV, with an app that writes down what it hears
# (apps/client/test/webos/hearing_app.dart). It takes some minutes, and needs what tool/build_webos.sh needs. PACKAGE=<file> tries one
# that was built before. Nothing of this proves what a real TV does.
# FOR_WEBOS_4=yes WEBOS=4 tries the package for TVs of 2018 and 2019 on one of those, where films lie on a plane and not in windows.
set -uo pipefail
source "$(dirname "$0")/env.sh"
[ -d "$webos_engine_root/engine" ] || { echo "the program for LG TVs on a pretended TV, because tool/setup.sh webos was not run"; exit 77; }
package=${PACKAGE:-}
if [ -z "$package" ]; then
  # In a place of its own: where packages usually land there may be one that somebody wants to hand on.
  made=$root/.toolchain/webos_hearing
  WITH_LG_KIT=no APP_SUFFIX=hearing PACKAGE_FOLDER=$made "$root/tool/build_webos.sh" --target test/webos/hearing_app.dart || exit 1
  package=$(echo "$made"/*.ipk)
fi
out=$root/.toolchain/webos_on_pc/out
failed=0

# Does the steps on a TV that has just been switched on.
try() {
  echo "$1"; shift
  "$root/tool/device/webos_on_pc.sh" "$package" wait:12 "$@" >"$root/.toolchain/webos_on_pc.log" 2>&1 || { cat "$root/.toolchain/webos_on_pc.log"; exit 1; }
}
# All of these lines are in the log of the app or of the TV, in this order. "never" in front of the first says that none is.
expect() {
  local what=$1 at=1 line found; shift
  for line in "$@"; do
    found=$(tail -n "+$at" "$out/both.log" | grep -nE -m 1 -- "$line" | cut -d: -f1)
    [ "$found" ] || { echo "  FAIL $what: nobody said \"$line\""; failed=1; return; }
    at=$((at + found))
  done
  echo "  ok   $what"
}
expect_none() {
  if grep -qE -- "$2" "$out/both.log"; then echo "  FAIL $1: $(grep -E -m 1 -- "$2" "$out/both.log")"; failed=1; else echo "  ok   $1"; fi
}
expect_once() {
  local times
  times=$(grep -cE -- "$2" "$out/both.log")
  if [ "$times" = 1 ]; then echo "  ok   $1"; else echo "  FAIL $1: \"$2\" is there $times times"; failed=1; fi
}
both() { cat "$out/app.log" "$out/tv.log" >"$out/both.log"; }

answers=$root/tool/device/webos_on_pc/answers.txt patience=0.6 kinds=("" yes)
window="heard: film window _Window_Id_1" place="shows 0,0 720x576 of 0,0 720x576 at 320,180 1280x720" gone="_Window_Id_1 is gone"
if [ "${WEBOS:-}" = 4 ]; then
  answers=$root/tool/device/webos_on_pc/answers_webos_4.txt patience=1.2 kinds=(yes)
  window="heard: film window plane" place=$window gone="\[plane\] given back"
fi

buttons=(red green yellow blue channelup channeldown guide play pause stop rewind forward up down left right ok back)
PATIENCE=$patience try "The remote" "${buttons[@]}" 1 9 0 293 294 289 290 291 292 303 614 614 hold:down move:"500 300" up move:"600 300" click wheel:1
both
for button in "${buttons[@]}" 1 9 0; do expected+=("heard: button down $button\$" "heard: button up $button\$"); done
expect "every button of Linux" "${expected[@]}"
expect "the buttons that only remotes of LG have" "heard: button down channelup" "heard: button up channelup" "heard: button down channeldown" \
  "heard: button down red" "heard: button down green" "heard: button down yellow" "heard: button down blue" "heard: button down back"
expect_once "an unknown button, told of once" "Nobody knows the button with the number 614"
expect "a button that is held" "heard: button down down" "heard: button again down" "heard: button again down" "heard: button again down" "heard: button up down"
expect "the pointer" "heard: pointer at 500 300" "heard: pointer at 600 300" "heard: press at 600 300" "heard: wheel [1-9]"
expect "the arrow goes with a button, and comes with the pointer" "arrow is that of the TV" "arrow is a picture of the app" "arrow is that of the TV"
expect "the TV tells of that as of a button" "the TV has its arrow come" "the TV has its arrow go" "the TV has its arrow come"
expect_none "which is none for the app" "button (down|again|up) 15000004a[ef]|Nobody knows the button with the number 119[89]"
expect_none "the TV takes every wish for the arrow" "\[tv\] refused"

try "The TV" idle:5 down:left focus:0 up:left focus:1 left down:right hide up:right hold:up show right bus:'getPowerState {"returnValue":true,"state":"Active Standby"}' again \
  bus:'getSystemSettings {"returnValue":true,"settings":{"localeInfo":{"locales":{"UI":"zh-Hant-TW"}}}}' wait:2 close wait:4
both
expect "it is told that the app is there" "The TV says of the app: .*registered"
expect "its language, and another one" "heard: language de-DE" "heard: language zh-Hant-TW"
expect "its services answer, once and again and again" "heard: answer {returnValue: true, utc" "heard: no answer null" "heard: power, asked once: Active\$" \
  "heard: power Active\$" "heard: power Active Standby"
expect_once "and not whoever has asked for one answer and has it" "\[bus\] -> getPowerState .*Active Standby"
expect "a window for films" "$window"
expect "a film has its place" "$place"
expect "out of sight and back" "heard: state paused" "heard: state resumed"
expect "a button counts as let go once somebody else has the buttons" "heard: button down left" "heard: button up left" "heard: button down left"
expect "and once another app is in front, which hears the end of it" "heard: button down right" "heard: button up right" "heard: button down right"
expect_none "and is not held for ever" "heard: button again"
expect "it stays the same one when somebody opens it again" "The TV says of the app: relaunch"
expect_none "and is not started anew" "starts it anew"
expect "it ends by itself when the TV closes it" "The app ended with 0"
looked=$(sed -nE 's/.* the app looked ([0-9]+) times .*/\1/p' "$out/both.log")
if ((${looked:-1000} < 60)); then echo "  ok   it sleeps while nothing happens"; else echo "  FAIL it woke up ${looked:-?} times in 5 s without a reason"; failed=1; fi

try "Opened again behind another app" hide wait:1 again wait:2 right hide wait:1 bus:'registerNativeApp {"returnValue":true,"event":"relaunch"}' wait:2 left
both
expect "it comes to the front by itself, whichever word the TV has for that" "heard: state paused" "The TV says of the app: relaunch" \
  "heard: state resumed" "heard: button down right" "heard: state paused" "The TV says of the app: relaunch" "heard: state resumed" "heard: button down left"
expect_none "and is not started anew" "starts it anew"

try "Closed behind another app" hide wait:1 close wait:3 start wait:12 right
both
expect "the next one has the buttons" "heard: state paused" "heard: size" "heard: button down right"

address='everyfin://title/s1/m1'
PARAMETERS="{\"windowLog\":true,\"parameters\":{\"contentTarget\":\"$address\"},\"switches\":{\"enable-impeller\":true,\"dart-flags\":\"x\"}}" \
  try "Started with parameters" bus:'registerNativeApp {"event":"relaunch","parameters":{"contentTarget":"everyfin://title/s1/m2"}}' \
  bus:'registerNativeApp {"event":"relaunch","parameters":"{\"contentTarget\":\"everyfin://title/s1/m3\"}"}' wait:14
both
expect "an address, and others from before the app was ready" "heard: address $address" "heard: address everyfin://title/s1/m2" \
  "heard: address everyfin://title/s1/m3"
expect_none "the codes in an address stay out of the log" "The TV says of the app: .*title/s1"
expect "a switch of the engine" "Started with enable-impeller=true" "[Ii]mpeller"
expect "the log of the window" "-> wl_compositor.*create_surface"
expect "no other switch" "Nobody may set dart-flags"

for old in "${kinds[@]}"; do
  OLD_TV=$old PARAMETERS='{"parameters":{"contentTarget":"everyfin://film"}}' try "Ended in the middle of a film${old:+, on a TV before webOS 26}" \
    film:"unload.after=800" wait:8 end wait:3
  both
  if [ "$old" ]; then
    expect "its media service has the film, and ends it" "Films go to the media service of the TV: .* has no NDL_MediaSetPlayer" \
      "\[bus\] <- luna://com.webos.media/load" "\[bus\] <- luna://com.webos.media/unload" "\[bus\] -> subscribe .*unloadCompleted"
  else
    expect_none "its library has the film" "luna://com.webos.media"
  fi
  expect "a film plays" "heard: film plays"
  expect "the app ends by itself, as after a word" "The app ended with 0\$"
  expect "and with all that belongs to an end" "The program ends by itself"
  expect "its window goes" "$gone"
  expect_none "and no film outlives that" "the TV freezes"
  expect_none "what signs somebody in is in no log" "not-for-a-log"
  [ "${WEBOS:-}" != 4 ] || expect "the plane has its picture, and goes after it" "\[plane\] there is a picture" "unloadCompleted" "$gone"
done

OLD_TV=yes PARAMETERS='{"parameters":{"contentTarget":"everyfin://film"}}' try "Ended while the next film comes, after one that did not go" \
  film:"unload.answer=never" wait:8 bus:'registerNativeApp {"event":"relaunch","parameters":{"contentTarget":"everyfin://nofilm"}}' wait:16 \
  film:"load.takes=2000" bus:'registerNativeApp {"event":"relaunch","parameters":{"contentTarget":"everyfin://film"}}' wait:1 end wait:4
both
expect "the app gives it up, and it goes" "heard: film plays" "\[bus\] <- luna://com.webos.media/unload .*_1Film" "unload got no answer" \
  "heard: film let go" "\[bus\] <- luna://com.webos.media/load" "\[bus\] <- luna://com.webos.media/unload .*_1Film" \
  "\[bus\] -> unload .*there is no such media.*_1Film" "The program ends by itself"
expect "the next one goes as well, though it was only coming" "\[bus\] <- luna://com.webos.media/unload .*_2Film" \
  "\[bus\] -> unload .*true.*_2Film" "The program ends by itself"
expect_none "and before what they are shown in" "the TV freezes"

NO_WINDOW=yes try "A TV without a window for it"
both
expect "it says so and ends" "The app ended with 1\$" "The app got no window"
expect_none "and does not crash" "ended by signal"

# A TV that does not know the app.
ignorant=$root/.toolchain/webos_answers.txt
sed '/registerNativeApp/d' "$answers" >"$ignorant"
ANSWERS=$ignorant OLD_TV=yes try "A TV that refuses" again wait:12
both
expect "a refusal is written down" "The TV says of the app: .*Service does not exist"
expect "what follows from it" "starts it anew" "heard: size"
exit $failed
