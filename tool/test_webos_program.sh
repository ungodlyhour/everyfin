#!/usr/bin/env bash
# Tries what of the program around the app for LG TVs needs no TV, compiled for this computer. tool/check.sh runs it.
set -euo pipefail
source "$(dirname "$0")/env.sh"
command -v c++ >/dev/null || { echo "the program for LG TVs, because there is no c++"; exit 77; }
webos=$root/apps/client/webos
made=$(mktemp -d)
trap 'rm -rf "$made"' EXIT
# The place it has in Sony's window code.
mkdir -p "$made/flutter/shell/platform/linux_embedded"
ln -s "$webos/window" "$made/flutter/shell/platform/linux_embedded/window"
compile() { c++ -std=c++17 -Wall -Wextra -Werror -g -fsanitize=address,undefined -pthread -I"$webos/runner" -o "$@"; }
compile "$made/test" -I"$made" "$webos"/test/program_test.cc "$webos"/window/{buttons,languages,wake}.cc "$webos"/runner/{data_folder,ending}.cc
"$made/test" "$made"
compile "$made/bus_test" -I"$webos/test/stand_ins" "$webos"/test/bus_test.cc "$webos"/runner/bus.cc
"$made/bus_test"
