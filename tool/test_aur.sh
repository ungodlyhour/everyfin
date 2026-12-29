#!/usr/bin/env bash
# tool/test_aur.sh [everyfin-<version>-x86_64.AppImage], or the file made by tool/build_linux.sh.
set -euo pipefail
if ! docker info >/dev/null 2>&1; then
  echo 'Testing everyfin-bin needs Docker. There is no Docker daemon available.'
  exit 77
fi
root=$(cd "$(dirname "$0")/.." && pwd)
if [[ $# == 0 ]]; then
  set -- "$root"/apps/client/build/linux/everyfin-*-x86_64.AppImage
fi
if [[ $# != 1 || ! -f $1 || ! ${1##*/} =~ ^everyfin-([0-9]+\.[0-9]+\.[0-9]+)-x86_64\.AppImage$ ]]; then
  echo 'Give one everyfin-<version>-x86_64.AppImage from a release or tool/build_linux.sh.' >&2
  exit 1
fi
version=${BASH_REMATCH[1]}
file=$(realpath "$1")
cd "$root"

# Only fetching the Arch packages needs the network.
deps=$(sed -n 's/^\s*depends = //p' packaging/aur/.SRCINFO | xargs)
image=$(docker build -q --build-arg "deps=$deps" - <<'DOCKER'
FROM archlinux:base-devel
ARG deps
RUN pacman -Syu --needed --noconfirm $deps namcap desktop-file-utils xorg-server-xvfb xorg-xauth xdotool mesa
DOCKER
)
docker run --rm -i --network=none -w /work -e HOME=/work -e TMPDIR=/work \
  -v "$file:/input:ro" -v "$root/packaging/aur:/code/packaging/aur:ro" \
  -v "$root/tool/toolchain/aur.sh:/code/tool/toolchain/aur.sh:ro" "$image" bash -eu -o pipefail -s "$version" <<'INSIDE'
file=everyfin-$1-x86_64.AppImage
cp /input "$file"
generate=/code/tool/toolchain/aur.sh
cp /code/packaging/aur/PKGBUILD .
chown nobody /work
runuser -u nobody -- makepkg --printsrcinfo | diff -u /code/packaging/aur/.SRCINFO -

# Try a new version and the maintainer line without changing the copy in the repository.
read -r sum _ < <(sha256sum "$file")
AUR_MAINTAINER=@TEST@ "$generate" 9.8.7 "$sum" next
grep -Fxq '# Maintainer: @TEST@' next/PKGBUILD
grep -Fq '/v9.8.7/everyfin-9.8.7-x86_64.AppImage' next/.SRCINFO
if "$generate" 9.8.7 invalid next 2>/dev/null || "$generate" invalid "$sum" next 2>/dev/null; then exit 1; fi
if AUR_MAINTAINER=$'two\nlines' "$generate" 9.8.7 "$sum" next 2>/dev/null; then exit 1; fi

"$generate" "$1" "$file" .
"$generate" "$1" "$sum" from-sum
for name in PKGBUILD .SRCINFO; do diff -u "$name" "from-sum/$name"; done
runuser -u nobody -- makepkg --printsrcinfo | diff -u .SRCINFO -
runuser -u nobody -- makepkg
package=(everyfin-bin-*.pkg.tar.zst)
[[ ${#package[@]} == 1 ]]
stat -c '%n: %s bytes' "${package[0]}"
pacman -U --noconfirm "${package[0]}"
pacman -Qlq everyfin-bin >installed
namcap PKGBUILD "${package[0]}" | tee findings

app=/usr/lib/everyfin
entry=/usr/share/applications/org.everyfin.desktop
desktop-file-validate "$entry"
grep -Fx 'StartupWMClass=org.everyfin' "$entry"
grep -Fx 'Icon=org.everyfin' "$entry"
grep -Fx 'Exec=everyfin %u' "$entry"
test -s /usr/share/icons/hicolor/scalable/apps/org.everyfin.svg
test -s /usr/share/licenses/everyfin-bin/sources.txt
test -s /usr/share/licenses/spdx/MPL-2.0.txt
test -s "$app/share/licences/mpv.txt"
test -s "$app/share/applications/org.everyfin.desktop"
test -s "$app/share/everyfin/steam/portrait.png"
test -f "$app/managed"
cmp src/squashfs-root/usr/everyfin /usr/bin/everyfin
if ! ldd "$app/everyfin" "$app"/lib/*.so* "$app"/lib/stand-ins/*.so* >libraries 2>&1 || grep -q 'not found' libraries; then
  cat libraries >&2
  exit 1
fi

# The runner shows the window only after Flutter has drawn the first frame.
runuser -u nobody -- env HOME=/work LIBGL_ALWAYS_SOFTWARE=1 timeout 30 xvfb-run -a bash -eu -c '
  everyfin &
  pid=$!
  trap "kill $pid" EXIT
  xdotool search --sync --onlyvisible --classname "^org\.everyfin$" getwindowname
'

pacman -R --noconfirm everyfin-bin
while read -r path; do
  [[ $path == */ || ( ! -e $path && ! -L $path ) ]] || { echo "$path was left behind"; exit 1; }
done <installed
test ! -d "$app"
test ! -d /usr/share/licenses/everyfin-bin
if grep ' E: ' findings; then exit 1; fi
INSIDE
