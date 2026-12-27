#!/usr/bin/env bash
# Runs inside the container. Compiles apps/client/android/dolby_vision for every kind of chip that the app for Android is for,
# and for this PC, whose Java tries it out in DiscDolbyVisionTest.kt. Cargo.lock has the checksum of each source.
set -euo pipefail
tools=$(echo "$ANDROID_HOME"/ndk/*/toolchains/llvm/prebuilt/linux-x86_64/bin)
export CARGO_HOME=/tmp/cargo CARGO_TARGET_DIR=/tmp/made
# Android 7.0, the newest before the oldest one that the app is for.
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER=$tools/aarch64-linux-android24-clang
export CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_LINKER=$tools/armv7a-linux-androideabi24-clang
export CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER=$tools/x86_64-linux-android24-clang
# Newer devices have memory in pages of 16 KB.
page=16384
export RUSTFLAGS="--remap-path-prefix=$CARGO_HOME=cargo -C link-arg=-Wl,-z,max-page-size=$page"
file=libdisc_dolby_vision.so

make() {
  local target=$1 folder=/out/$2
  cargo build --release --locked --manifest-path /code/Cargo.toml --target "$target"
  mkdir -p "$folder"
  cp "$CARGO_TARGET_DIR/$target/release/$file" "$folder/"
  local align
  for align in $("$tools/llvm-readelf" --program-headers --wide "$folder/$file" | awk '$1 == "LOAD" { print $NF }'); do
    ((align >= page)) || { echo "$2 has a part for pages of no more than $((align)) bytes"; exit 1; }
  done
}
make aarch64-linux-android arm64-v8a
make armv7-linux-androideabi armeabi-v7a
make x86_64-linux-android x86_64
make x86_64-unknown-linux-gnu pc
