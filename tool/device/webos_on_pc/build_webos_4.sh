#!/bin/bash
# Makes the stand-ins for webOS 4, in the image: the same as in build.sh, against the libraries of its time. They land in /tv4.
set -euo pipefail
arm=arm-linux-gnueabi
old=/old/usr/lib/$arm
mkdir -p /tv4
cd /made
library() {
  local name=$1; shift
  # The compiler has a C library of its own, and would take that one first.
  "$arm-gcc" --sysroot=/old "-L$old" "-L/old/lib/$arm" -shared -fPIC -O1 -w "-Wl,-soname,$name" -o "/tv4/$name" "$@" -lpthread
}
# These TVs have no films in windows.
library libwayland-webos-client.so.1 webos-shell.c webos-input-manager.c text.c "$old/libwayland-client.so.0"
library libPmLogLib.so.3 /code/pmlog.c
library libluna-service2.so.3 /code/luna-service2.c "/old/lib/$arm/libglib-2.0.so.0"
# Theirs lacks what the app needs for films, and says so by not having it.
echo 'int NDL_MediaInit(int unused) { return -1; } int NDL_MediaLoadWithOption(const char* address, const char* options) { return -1; }' >ndl.c
library libNDL_media.so.1 ndl.c
gcc -O1 -Wall -Werror -o /tv4/old_kernel /code/old_kernel.c
[ -e "$old/libwayland-egl.so.1" ] || ln -s "$(basename "$(find "$old" -name 'libwayland-egl.so.*' | head -1)")" "$old/libwayland-egl.so.1"
ln -sf libwayland-egl.so.1 "$old/libwayland-egl.so"
# None of them may ask for more than that time had.
newest=$("$arm-objdump" -T /tv4/*.so.* | grep -oE 'GLIBC_[0-9.]+' | sort -V | tail -1)
[ "$(printf '%s\n' "$newest" GLIBC_2.24 | sort -V | tail -1)" = GLIBC_2.24 ] || { echo "A stand-in asks for $newest"; exit 1; }
