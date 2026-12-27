#!/usr/bin/env bash
# Builds the part of the app for Android that is written in Rust, in a container: apps/client/android/dolby_vision, with libdovi.
# That is only done again once something about it has changed. It lands in .toolchain/dolby_vision, with a folder for each kind
# of chip. tool/build_android.sh calls this by itself.
set -euo pipefail
source "$(dirname "$0")/env.sh"
recipe=$root/tool/toolchain
code=$root/apps/client/android/dolby_vision
made=$root/.toolchain/dolby_vision
version=$(cat "$recipe"/{android.Dockerfile,dolby_vision*} "$code"/{Cargo.toml,Cargo.lock,src/*} | sha256sum | cut -d ' ' -f 1)
if [ "$(cat "$made/version" 2>/dev/null)" = "$version" ]; then exit; fi

docker build --build-arg "ANDROID_IMAGE=$android_image" -t "$dolby_vision_image" -f "$recipe/dolby_vision.Dockerfile" "$recipe"
rm -rf "$made"
mkdir -p "$made"
docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$recipe:/recipe:ro" -v "$code:/code:ro" -v "$made:/out" \
  "$dolby_vision_image" bash /recipe/dolby_vision.sh
echo "$version" >"$made/version"
