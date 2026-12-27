#!/usr/bin/env bash
# Runs the tests of a package in Chromium, which nobody sees, as the web app is compiled: with "dart2js" to JavaScript, with
# "dart2wasm" to WebAssembly.
#   tool/test_in_browser.sh <compiler> <package> [<argument of dart test>]...    such as --plain-name
# BROWSER has the path of the browser. By itself it is the one that is installed. Ends with 77 when there is none.
# What cannot run in a browser says so itself, with testOn: 'vm'.
set -euo pipefail
source "$(dirname "$0")/env.sh"
compiler=$1 package=$2
shift 2
browser=${BROWSER:-$(command -v chromium google-chrome chromium-browser | head -1 || true)}
[ -x "$browser" ] || { echo "tests in a browser, as there is no Chromium. BROWSER has its path."; exit 77; }

cd "$root/packages/$package"
# All of them in one, or the compiler would have to begin two hundred times. Both compilers may be at it side by side.
place=.dart_tool/in_browser/$compiler
rm -rf "$place"
mkdir -p "$place/outside/tool" "$place/outside/plugin"
tests=$(grep -L "^@TestOn('vm')" test/*_test.dart | xargs -n1 basename -s .dart)
{
  echo "import 'package:test/test.dart';"
  for test in $tests; do echo "import '../../../test/$test.dart' as $test;"; done
  echo 'void main() {'
  # A group for each, or what one of them sets up would be set up for all.
  for test in $tests; do echo "  group('$test', $test.main);"; done
  echo '}'
} >"$place/all_test.dart"
# Files that others read as well. The page of a test sees only what lies in the package.
cp -r "$root/conformance" "$place/outside/"
cp -r "$root/plugin/examples" "$place/outside/plugin/"
cp "$root"/tool/*.json "$place/outside/tool/"
mkdir -p "$root/.toolchain"
work=$(mktemp -d -p "${TMPDIR:-$root/.toolchain}")
trap 'rm -rf "$work"' EXIT
# It puts a socket into the folder for what is thrown away, and the path of one may not be long.
printf '#!/bin/sh\ncd "%s" && TMPDIR=. exec "%s" --no-sandbox --mute-audio "$@"\n' "$work" "$browser" >"$work/browser"
chmod +x "$work/browser"
TMPDIR=$work CHROME_EXECUTABLE=$work/browser "$dart" test --platform chrome --compiler "$compiler" --timeout 2x "$@" "$place/all_test.dart"
