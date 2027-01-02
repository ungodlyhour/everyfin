#!/usr/bin/env bash
# Inside one distribution, first with its own repositories, then only the two local snapshots.
set -euo pipefail
before=$1 after=$2
base=http://127.0.0.1:8765/linux
name=everyfin
app=/usr/lib/everyfin
if command -v apt-get >/dev/null; then
  manager=apt
  config=/etc/apt/sources.list.d/everyfin.sources
elif command -v dnf >/dev/null; then
  manager=dnf
  config=/etc/yum.repos.d/everyfin.repo
elif command -v pacman >/dev/null; then
  manager=pacman
  config=/etc/pacman.conf
else
  manager=zypper
  config=/etc/zypp/repos.d/everyfin.repo
fi

check() {
  local version=$1
  if [[ $manager == apt ]]; then
    dpkg-query -W -f='${Version}\n' "$name" | grep -Fx "$version-1"
    dpkg-query -L "$name"
  elif [[ $manager == pacman ]]; then
    pacman -Q "$name" | grep -Fx "$name $version-1"
    pacman -Qlq "$name"
  else
    rpm -q "$name" --queryformat '%{VERSION}-%{RELEASE}\n' | grep -Fx "$version-1"
    rpm -ql "$name"
  fi >installed
  test -f "$app/managed"
  test -x /usr/bin/everyfin
  test -s /usr/share/applications/org.everyfin.desktop
  test -s /usr/share/icons/hicolor/scalable/apps/org.everyfin.svg
  test -s "$app/share/licences/mpv.txt"
  test -s "$app/share/applications/org.everyfin.desktop"
  test -s "$app/share/everyfin/steam/portrait.png"
  if ! ldd "$app/everyfin" "$app"/lib/*.so* "$app"/lib/stand-ins/*.so* >libraries 2>&1 || grep -q 'not found' libraries; then
    cat libraries >&2
    exit 1
  fi
  echo "Installed $version and all libraries resolved"
}

update() {
  case $manager in
    apt) DEBIAN_FRONTEND=noninteractive apt upgrade -y ;;
    dnf) dnf -y --repo=everyfin upgrade ;;
    pacman) pacman -Su --noconfirm ;;
    zypper) zypper -n update -r everyfin ;;
  esac
}

if [[ $3 == install ]]; then
  if [[ $manager != pacman ]]; then curl -fsSL "$base/${config##*/}" -o "$config"; fi
  case $manager in
    apt)
      apt-get update
      DEBIAN_FRONTEND=noninteractive apt install -y --no-install-recommends "$name"
      mkdir other
      for file in /etc/apt/sources.list /etc/apt/sources.list.d/*; do
        if [[ -f $file && $file != "$config" ]]; then mv "$file" other/; fi
      done ;;
    dnf) dnf -y install "$name" ;;
    pacman)
      # As in the README, with the key of this test.
      curl -fsSL "$base/everyfin.asc" | pacman-key --add -
      pacman-key --lsign-key "$(curl -fsSL "$base/everyfin.asc" | gpg --show-keys --with-colons | sed -n 's/^fpr:*\([^:]*\):$/\1/p')"
      printf '\n[everyfin]\nServer = %s/arch\n' "$base" | tee -a "$config"
      pacman -Syu --noconfirm "$name"
      sed -i '/^\[core\]/,/^\[everyfin\]/{/^\[everyfin\]/!d}' "$config" ;;
    zypper) zypper -n --gpg-auto-import-keys install "$name" ;;
  esac
  check "$before"
  exit
fi

touch upgrade
case $manager in
  apt) apt update ;;
  dnf) dnf -y --repo=everyfin --refresh makecache ;;
  pacman) pacman -Sy ;;
  zypper) zypper -n refresh -f everyfin ;;
esac
mkdir changed
cp /packages/"$after"/release/* changed/
for file in changed/*; do printf BAD | dd of="$file" conv=notrunc status=none; done
touch tamper
if update >refusal 2>&1 || ! grep -Ei 'hash sum mismatch|checksum|digest|verification failed|invalid or corrupted package' refusal; then
  cat refusal
  exit 1
fi
echo "Changed package refused by $manager"
check "$before"
unlink tamper
update
check "$after"

mkdir home
chown nobody home
coproc screen { Xvfb -displayfd 1 -screen 0 1280x720x24 -ac -nolisten tcp; }
read -r display <&"${screen[0]}"
runuser -u nobody -- env HOME="$PWD/home" DISPLAY=:"$display" LIBGL_ALWAYS_SOFTWARE=1 timeout 30 bash -eu -c '
  everyfin &
  trap "kill $!" EXIT
  xdotool search --sync --onlyvisible --classname "^org\.everyfin$" getwindowname
'
case $manager in
  apt) apt purge -y "$name" ;;
  dnf) dnf -y --repo=everyfin remove --no-autoremove "$name" ;;
  pacman) pacman -R --noconfirm "$name" ;;
  zypper) zypper -n remove "$name" ;;
esac
while read -r path; do
  [[ -d $path || ( ! -e $path && ! -L $path ) ]] || { echo "$path was left behind"; exit 1; }
done <installed
test ! -d "$app"
test ! -d /usr/share/licenses/everyfin
test ! -d /usr/share/doc/everyfin
echo "Clean removal on $manager"
