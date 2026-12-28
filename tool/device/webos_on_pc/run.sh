#!/bin/bash
# In the container: shows the app that lies in /app and does the steps, see tool/device/webos_on_pc.sh.
set -uo pipefail
declare -A codes=([back]=412 [ok]=28 [up]=103 [down]=108 [left]=105 [right]=106 [red]=398 [green]=399 [yellow]=400
  [blue]=401 [channelup]=402 [channeldown]=403 [guide]=362 [play]=207 [pause]=119 [stop]=128 [rewind]=168 [forward]=208
  [exit]=174 [home]=773 [1]=2 [2]=3 [3]=4 [4]=5 [5]=6 [6]=7 [7]=8 [8]=9 [9]=10 [0]=11)
# How long the app has for each button. Everything is drawn without a graphics chip, and by a pretended processor.
PATIENCE=${PATIENCE:-2.5}
export XDG_RUNTIME_DIR=/run/tv-user WAYLAND_DISPLAY=tv
mkdir -m 700 -p "$XDG_RUNTIME_DIR" && mkfifo /run/tv /run/luna

weston --backend=headless --renderer=pixman --width=1920 --height=1080 --shell=/tv/webos --socket=tv \
  --debug --idle-time=0 >>/out/tv.log 2>&1 &
until [ -S "$XDG_RUNTIME_DIR/tv" ]; do
  jobs %1 >/dev/null 2>&1 && sleep 0.1 || { cat /out/tv.log; exit 1; }
done

# The app fetches and opens films as on a TV, and nobody sees them.
source=ndl_media.cc
if [[ ${REAL_FILMS:-} == yes ]]; then
  source=ndl_mpv.cc
  export MPV_LIBRARY=/usr/lib/arm-linux-gnueabi/libmpv.so.2
fi
export STAND_IN=/run/film
touch "$STAND_IN"
mkdir -p /out/lib
compiler=(arm-linux-gnueabi-g++) libraries=/tv:/out/lib tv=(qemu-arm-static)
if [[ ${WEBOS:-} == 4 ]]; then
  # Everything of that time, see the Dockerfile. The compiler of the app makes what runs with that as well.
  kit=/made/kit/bin/arm-webos-linux-gnueabi OLD_TV=yes
  compiler=("$kit-g++" -static-libstdc++ -static-libgcc)
  tv=(/tv4/old_kernel qemu-arm-static -L /old) libraries=/tv4:/old/lib/arm-linux-gnueabi:/old/usr/lib/arm-linux-gnueabi:/out/lib
  "$kit-gcc" -O1 -fPIC -shared -Wl,-soname,libAcbAPI.so.1 /stand_ins/acb.c -lpthread -o /out/lib/libAcbAPI.so.1
fi
make_library() { "${compiler[@]}" -std=c++17 -O1 -fPIC -shared -Wl,-Bsymbolic -Wl,-soname,"$1" -I/ndl "${@:2}" -o "/out/lib/$1"; }
make_library libNDL_media.so.1 ${OLD_TV:+-DOLD_TV} "/stand_ins/$source"
make_library libmedia_service.so "/stand_ins/$source" /stand_ins/media_service.cc
# An older one says so.
sed "${OLD_TV:+s/11\.2\.0/5.4.2/g}" /code/answers.txt >/run/answers.txt

cd /app/usr/palm/applications/*
id=$(sed -nE 's/.*"id": *"([^"]+)".*/\1/p' appinfo.json)
start() {
  local program
  rm -f "$STAND_IN.there"
  program=$(sed -nE 's/.*"main": *"([^"]+)".*/\1/p' appinfo.json)
  LD_LIBRARY_PATH=$PWD/lib:$libraries LIBGL_ALWAYS_SOFTWARE=1 ${NO_WINDOW:+env WAYLAND_DISPLAY=nobody} "${tv[@]}" "./$program" ${PARAMETERS:+"$PARAMETERS"} 2>&1
  echo "The app ended with $?"
  if [ -e /run/anew ]; then
    rm /run/anew
    start
  fi
}
start >>/out/app.log &

tell() { timeout 5 bash -c 'echo "$2" >"$1"' - "$1" "$2" || echo "Nobody took: $2"; }
event() { tell /run/luna "getAppLifeEvents {\"returnValue\":true,\"appId\":\"$id\",\"event\":\"$1\"}"; }
press() {
  local code=${codes[$1]:-$1}
  tell /run/tv "key $code"
  sleep "$PATIENCE"
}
hold() {
  local code=${codes[$1]:-$1}
  tell /run/tv "down $code"
  for ((time = 0; time < 20; time++)); do
    sleep 0.1
    tell /run/tv "repeat $code"
  done
  tell /run/tv "up $code"
  sleep "$PATIENCE"
}
find_app() {
  local program
  for program in /proc/[0-9]*; do
    [[ $(readlink "$program/exe") == */qemu-arm* ]] || continue
    echo "${program#/proc/}"
    return
  done
}
# How often the main thread of the app has gone to sleep. Whoever is asleep has not looked whether there is something to do.
naps() { awk '/^voluntary/ {print $2}' "/proc/$(find_app)/status"; }
idle() {
  local before
  before=$(naps)
  sleep "$1"
  echo "[tv] in $1 s the app looked $(($(naps) - before)) times for something to do" >>/out/tv.log
}
for step in "$@"; do
  value=${step#*:}
  case $step in
  wait:*) sleep "$value" ;;
  shot:*)
    (cd "$XDG_RUNTIME_DIR" && rm -f wayland-screenshot* && weston-screenshooter 2>/dev/null && mv wayland-screenshot* "/out/$value.png") ;;
  hide) tell /run/tv "state 1" && event background ;;
  show) tell /run/tv "state 3" && event foreground ;;
  hold:*) hold "$value" ;;
  down:* | up:*) tell /run/tv "${step%%:*} ${codes[$value]:-$value}" ;;
  idle:*) idle "$value" ;;
  film:*) echo "$value" >"$STAND_IN" ;;
  # As webOS 11.2 says it. The open webOS names it "event", for which there is bus:.
  again) tell /run/luna 'registerNativeApp {"returnValue":true,"message":"relaunch","parameters":{}}' ;;
  bus:*) tell /run/luna "$value" ;;
  start) start >>/out/app.log & ;;
  end) kill -TERM "$(find_app)" && sleep "$PATIENCE" ;;
  move:* | type:* | wheel:* | click | close | focus:* | state:*) tell /run/tv "${step/:/ }" && sleep "$PATIENCE" ;;
  *) press "$step" ;;
  esac
done
