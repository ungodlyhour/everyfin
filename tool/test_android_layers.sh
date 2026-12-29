#!/usr/bin/env bash
# Leaves the app for another one and comes back, while the device is so busy that the app stands still in between, and checks
# that no layer of what it drew before is left. Android keeps such a one by itself before version 12, see OldLayers.kt.
#   test_android_layers.sh <emulator as adb calls it> [app]
# Needs an emulator that lets adb be root, with Android 10 or later, and a build of the app on it. On Android 8 and 9 the layer
# stays and is empty, so there only the picture of a video tells.
set -euo pipefail
device=$1
app=${2:-org.everyfin.dev}
# How long after leaving the app stands still, in seconds. Which of them does it depends on how fast the device is.
moments=(0.02 0.15 0.3 0.45 0.6)

on() { adb -s "$device" shell "$@" </dev/null; }
open_app() { on monkey -p "$app" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; }
count_layers() { on dumpsys SurfaceFlinger --list | grep -c "^SurfaceView - $app/" || true; }

adb -s "$device" root >/dev/null
adb -s "$device" wait-for-device
before=0
for ((tries = 0; tries < 10 && before == 0; tries++)); do
  open_app
  sleep 3
  before=$(count_layers)
done
((before > 0)) || { echo "$app does not draw." >&2; exit 1; }

for moment in "${moments[@]}"; do
  on "app=\$(pidof $app); am start -a android.settings.SETTINGS >/dev/null 2>&1 & sleep $moment; kill -STOP \$app; sleep 1.5"
  open_app
  on "sleep 1; kill -CONT \$(pidof $app); sleep 1.5"
  after=$(count_layers)
  echo "Still for a while $moment s after leaving: $after of $before"
  ((after <= before)) || { echo "An old layer has stayed." >&2; exit 1; }
done
