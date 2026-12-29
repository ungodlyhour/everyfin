#!/usr/bin/env bash
# tool/test_appimage_update.sh <old AppImage with Install> <new AppImage>
# Both the releases page and Jellyfin live on the container's loopback. Both AppImages mount from copies inside it.
set -euo pipefail
[[ $# == 2 ]] || { echo "Usage: $0 <old AppImage> <new AppImage>" >&2; exit 2; }
old=$(realpath -e "$1")
new=$(realpath -e "$2")
here=$(cd "$(dirname "$0")" && pwd)
image=${APPIMAGE_TEST_IMAGE:-}
if [[ -z $image ]]; then
  image=$(docker build -q - <<'DOCKER'
FROM ubuntu:22.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ca-certificates dbus-x11 libgtk-3-0 libgl1-mesa-dri libegl-mesa0 libgl1 libegl1 libgles2 libxtst6 \
    fuse3 openssl python3 xauth xvfb
DOCKER
  )
fi
docker run -i --rm --init --network none --add-host github.com:127.0.0.1 \
  --device /dev/fuse --cap-add SYS_ADMIN --security-opt apparmor=unconfined \
  -v "$old:/old:ro" -v "$new:/new:ro" -v "$here:/tool:ro" -w /work \
  -e HOME=/work -e TMPDIR=/work -e SteamGamepadUI=1 -e LIBGL_ALWAYS_SOFTWARE=1 -e GDK_BACKEND=x11 \
  "$image" bash -eu <<'INSIDE'
openssl req -newkey rsa:2048 -nodes -x509 -days 1 -subj /CN=github.com -addext subjectAltName=DNS:github.com \
  -keyout local.key -out local.crt 2>/dev/null
cat local.crt >>/etc/ssl/certs/ca-certificates.crt
cp /old 'Our films'
cp /new Next
chmod 700 'Our films' Next
chown -R nobody /work
exec timeout 150 setpriv --reuid=nobody --regid=nogroup --clear-groups \
  xvfb-run -a -s '-screen 0 1280x800x24 -nolisten tcp' dbus-run-session -- python3 -B /tool/appimage_update.py
INSIDE
