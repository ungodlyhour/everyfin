#!/usr/bin/env bash
# tool/test_packages.sh <folder with the three downloads of both versions> [old] [new]
set -euo pipefail
skip() { echo "Testing the repositories needs $1."; exit 77; }
docker info >/dev/null 2>&1 || skip Docker
command -v python3 >/dev/null || skip Python
root=$(cd "$(dirname "$0")/.." && pwd)
folder=$(realpath -m "${1:-$root/.toolchain/release}")
old=${2:-0.6.0} new=${3:-0.6.1}
cd "$root"
mkdir -p .toolchain
work=$(mktemp -d "$root/.toolchain/packages.XXXXXX")
trap 'rm -rf "$work"' EXIT
for version in "$old" "$new"; do
  for file in everyfin-"$version"{-x86_64.AppImage,-windows-x64.zip,.dmg}; do
    [[ -s $folder/$file ]] || skip "$file in $folder"
    cp "$folder/$file" "$work/"
  done
done
tool/packages.py "$new" "$work" --test-upgrade-from "$old"
packages=$work/test-packages

try_linux() (
  set -e
  image=$(docker build -q --build-arg "system=$1" - < packaging/test.Dockerfile)
  id=$(docker run -d --init -v "$packages:/packages:ro" -v "$root:/code:ro" -w /work "$image" sleep 1200)
  trap 'docker exec "$id" tail -12 requests || true; docker rm -fv "$id" >/dev/null' EXIT
  docker exec "$id" mkfifo ready
  docker exec -d "$id" bash -c 'python3 /code/packaging/test_server.py "$@" >ready 2>requests' serve "$old" "$new"
  docker exec "$id" timeout 10 head -1 ready
  docker exec "$id" bash /code/packaging/test_linux.sh "$old" "$new" install
  docker network disconnect bridge "$id"
  docker exec "$id" bash /code/packaging/test_linux.sh "$old" "$new" upgrade
)
# Use separate containers so a failure on one distribution still leaves results for the others.
declare -A jobs
for system in debian:bookworm-slim ubuntu:22.04 fedora:latest opensuse/leap:16.0 archlinux:latest; do
  name=${system%%[:/]*}
  try_linux "$system" >"$work/$name.log" 2>&1 &
  jobs[$name]=$!
done
packaging/test_desktops.sh "$packages/$new" >"$work/desktop.log" 2>&1 &
jobs[desktop]=$!
status=0
for name in "${!jobs[@]}"; do
  if wait "${jobs[$name]}"; then
    echo "Passed on $name"
    grep -E 'Installed [0-9]|Clean removal|^Everyfin$|Scoop schema|no offenses|^Changed package' "$work/$name.log" || true
  else
    echo "Failed on $name"
    tail -60 "$work/$name.log"
    status=1
  fi
done
exit "$status"
