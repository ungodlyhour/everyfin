#!/usr/bin/env bash
# Leaves the app and comes back to a screen on which nothing is drawn, as when Flutter waits for a beat of the screen that Android has
# lost, and checks that the app notices, ends and is there once more. See FirstSight.kt.
#   test_android_sight.sh <device as adb calls it> [app]
# Needs a build of the app for development on it, and Android 8 or later: before that a window counts as drawn without Flutter.
set -euo pipefail
device=$1
app=${2:-org.everyfin.dev}
here=$(dirname "$0")
# The app waits for three seconds. What is left is for the start.
patience=20

on() { adb -s "$device" shell "$@" </dev/null; }
find_process() { on pidof "$app" || true; }
# Android gives the keys to a window only once something has been drawn on it, or a second later. Below this it lists every other window.
is_there() { on dumpsys input | sed -n '/FocusedWindows\?:/,/^  [A-Z]/p' | grep " $app/" >/dev/null; }
# In another process than the one named.
wait_until_there() {
  for ((second = 1; second <= patience; second++)); do
    if [[ $(find_process) != "$1" ]] && is_there; then
      echo "$second"
      return
    fi
    sleep 1
  done
  return 1
}

# Nothing is drawn from the second time on that somebody sees the app. Not to the settings meanwhile, which are a mere panel beside it
# on a TV.
leave() {
  on input keyevent HOME
  sleep 3
}
come_back() {
  on am start -n "$app/org.everyfin.MainActivity" "$@" >/dev/null 2>&1
  # Somebody who sees nothing presses a key, and from then on Android counts. That only ends once the key has gone somewhere.
  on input keyevent DPAD_DOWN >/dev/null 2>&1 &
}
expect_it_again() {
  took=$(wait_until_there "$before") || { echo "$1: still nothing after $patience s." >&2; exit 1; }
  echo "$1: there again after about $took s"
}
begin() {
  APP=$app "$here/device/android.sh" "$device" start stuck >/dev/null
  wait_until_there "" >/dev/null || { echo "$app does not draw at all." >&2; exit 1; }
  before=$(find_process)
  leave
}

begin
come_back
expect_it_again "Coming back"

begin
come_back -a android.intent.action.VIEW -d everyfin://title/none
expect_it_again "With a title from the start page"
# The flags are those of Again.kt.
on dumpsys activity activities | grep 'dat=everyfin:.*flg=0x10008000' >/dev/null || { echo "The title got lost." >&2; exit 1; }

begin
come_back
sleep 2
leave
for ((second = 1; second <= 8; second++)); do
  ! is_there || { echo "It came back over what somebody had left it for." >&2; exit 1; }
  sleep 1
done
come_back
expect_it_again "After leaving early"
