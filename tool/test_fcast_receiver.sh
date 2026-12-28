#!/usr/bin/env bash
# Run from a Linux x86-64 checkout with Docker and the usual Dart SDK. No display, sound or account needed.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$root"
if [[ ! -x $dart ]]; then
  # A checkout prepared with an external Flutter SDK records its location here.
  dart=$(command -v dart || python3 - <<'PYTHON'
import json
from urllib.parse import urlparse
from urllib.request import url2pathname
with open('packages/core/.dart_tool/package_config.json') as config:
    print(url2pathname(urlparse(json.load(config)['flutterRoot']).path) + '/bin/cache/dart-sdk/bin/dart')
PYTHON
)
fi
[[ -x $dart ]] || { echo 'Set FLUTTER_TIZEN_ROOT or put dart on PATH.' >&2; exit 1; }
sdk=$(dirname "$(dirname "$(readlink -f "$dart")")")
name=everyfin-fcast-$$-$RANDOM
docker run --cpus 4 --memory 4g --name "$name" --init --detach \
  -e TMPDIR=/work -e HOME=/work -e XDG_RUNTIME_DIR=/work/run -e XDG_DATA_HOME=/work/data \
  -e DISPLAY=:46 -e LIBGL_ALWAYS_SOFTWARE=1 -e GDK_BACKEND=x11 -e XDG_SESSION_TYPE=x11 \
  -e WGPU_BACKEND=gl -e SDL_AUDIODRIVER=dummy -e GST_AUDIO_SINK=fakesink debian:trixie-slim sleep 1800
trap 'docker rm -f -v "$name"' EXIT

docker cp "$sdk" "$name:/dart"
docker exec "$name" mkdir -p /work/core /work/cast /work/jellyfin_api
for p in core cast jellyfin_api; do docker cp "packages/$p/lib" "$name:/work/$p/"; done
docker cp tool/fcast_receiver.dart "$name:/work/"

docker exec -i "$name" bash -eu <<'INSIDE'
cd /work
mkdir -m 700 run
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
  ca-certificates flatpak xvfb xdotool ffmpeg fonts-dejavu-core python3-zeroconf \
  libgl1-mesa-dri mesa-vulkan-drivers libglx-mesa0 dbus-x11 >/work/packages

# Use the published receiver and its matching runtime directly inside Docker. No privileged nested sandbox.
flatpak --user remote-add flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak --user install --noninteractive --no-related flathub org.fcast.Receiver
ln -s /work/data/flatpak/runtime/org.freedesktop.Platform/x86_64/*/active/files runtime
ln -s /work/data/flatpak/app/org.fcast.Receiver/x86_64/stable/active/files receiver
python3 - <<'PY'
import json
with open('packages.json', 'w') as out:
    json.dump({'configVersion': 2, 'packages': [
        {'name': p, 'rootUri': p + '/', 'packageUri': 'lib/', 'languageVersion': '3.8'}
        for p in ['core', 'cast', 'jellyfin_api']
    ]}, out)
PY
ffmpeg -v error -f lavfi -i testsrc2=size=320x180:rate=25:duration=12 -c:v libx264 -preset ultrafast \
  -g 25 -movflags +faststart film.mp4
Xvfb :46 -screen 0 1280x720x24 -nolisten tcp -ac >xlog 2>&1 </dev/null &
libs=/work/runtime/lib/x86_64-linux-gnu
run=("$libs/ld-linux-x86-64.so.2" --library-path "/work/receiver/lib:$libs" /work/receiver/bin/fcast-receiver)
"${run[@]}" --version
for version in 4 3; do
  "${run[@]}" --no-systray --fullscreen --ui-scale 1 >receiver.log 2>&1 </dev/null &
  pid=$!
  python3 - <<'PY' >offer
import socket
import threading
from zeroconf import Zeroconf, ServiceBrowser, ServiceListener

here = socket.gethostbyname(socket.gethostname())
found = threading.Event()

class Browse(ServiceListener):
    def add_service(self, z, kind, name):
        info = z.get_service_info(kind, name)
        if info and here in info.parsed_addresses() and not found.is_set():
            print(info.port, info.properties[b'fp'].decode())
            found.set()

    update_service = add_service

    def remove_service(self, *args):
        pass

with Zeroconf(interfaces=[here]) as z:
    browser = ServiceBrowser(z, '_fcast._tcp.local.', Browse())
    if not found.wait(15):
        raise SystemExit("Missing FCast announcement")
PY
  read -r port key <offer
  timeout 100 /dart/bin/dart --packages=packages.json fcast_receiver.dart "$version" "$port" "$key" "$pid"
  wait "$pid" 2>/dev/null || test "$?" = 137
done
INSIDE
