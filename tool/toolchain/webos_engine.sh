#!/usr/bin/env bash
# Makes what the app for LG TVs is built with, out of nothing but open sources: Flutter's engine for such a TV, and the program
# around the app, which is Sony's window code for Flutter with changes of ours. Nothing of LG's kit is needed for it, or looked for.
#   webos_engine.sh           both. The engine comes from GitHub, where release_webos_engine.sh has put it. Where there is none, as
#                             after a change to what it is made of, it is made here: 12 GB of disk and five minutes with 64
#                             processors, more than an hour with four
#   webos_engine.sh program   the program alone, in seconds
#   webos_engine.sh key       says by what name the engine is kept, which changes only with what it is made of
# FOR_WEBOS_4=yes makes another engine, beside the first one, which also runs on TVs of 2018 and 2019: against the older libraries in
# webos_4_libraries.txt, with the change in webos_4_engine.patch. Nobody has tried it on a TV yet, so nothing uses it by itself.
# At the end it says the checksums of what is there. Those of the engine have to be the ones in webos_engine.sha256.
# FROM_SOURCE=yes makes the engine here in any case. KEEP_SOURCE=yes leaves its source there. BUILD_CPUS and BUILD_MEMORY are how
# much that may take.
set -euo pipefail

# Runs in the container, with the network, and leaves everything in /made.
fetch() {
  local wanted=" $* " name kind sum address
  mkdir -p /made/downloads
  while read -r name kind sum address; do
    [[ $name != \#* && $wanted == *" $kind "* ]] || continue
    if [ "$kind" = code ]; then
      [ -d "/made/source/$name" ] || git init --quiet "/made/source/$name"
      git -C "/made/source/$name" fetch --quiet --depth 1 "$address" "$sum"
      git -C "/made/source/$name" checkout --quiet --detach "$sum"
      continue
    fi

    local file=/made/downloads/$name-${sum:0:12}
    [ -f "$file" ] || { curl -fsSL --retry 3 -o "$file.part" "$address" && mv "$file.part" "$file"; }
    echo "$sum  $file" | sha256sum --check --quiet
    [ "$kind" = archive ] || continue
    if [ "$(cat "/made/$name/.made-of" 2>/dev/null)" != "$sum" ]; then
      rm -rf "/made/$name"
      mkdir "/made/$name"
      tar -xf "$file" -C "/made/$name" --strip-components 1
      # The compiler writes down where it lies.
      [ "$name" != kit ] || "/made/kit/relocate-sdk.sh"
      echo "$sum" >"/made/$name/.made-of"
    fi
  done </recipe/webos_sources.txt
}

# Flutter's own way, which knows by checksum what belongs to its commit.
fetch_flutter() {
  local source=/made/source/flutter
  export DEPOT_TOOLS_UPDATE=0 DEPOT_TOOLS_METRICS=0 PATH=/made/source/depot_tools:$PATH
  [ -d "$source" ] || git init --quiet "$source"
  git -C "$source" fetch --quiet --depth 1 https://github.com/flutter/flutter.git "$FLUTTER_COMMIT"
  git -C "$source" checkout --quiet --force --detach "$FLUTTER_COMMIT"
  # It looks there for its own address, and for the version that it is.
  git -C "$source" remote get-url origin >/dev/null 2>&1 || git -C "$source" remote add origin https://github.com/flutter/flutter.git
  cat >"$source/.gclient" <<'END'
solutions = [{
  "name": ".", "url": "https://github.com/flutter/flutter.git", "deps_file": "DEPS", "managed": False,
  "custom_deps": {}, "safesync_url": "",
  "custom_vars": {
    "download_android_deps": False, "download_windows_deps": False, "download_fuchsia_deps": False, "download_emsdk": False,
    "download_esbuild": False, "download_jdk": False, "setup_githooks": False, "use_cipd_goma": False, "use_rbe": False,
  },
}]
END
  (cd /made/source/depot_tools && ./ensure_bootstrap)
  cd "$source"
  gclient sync --no-history --shallow -D --nohooks -j 16
  gclient runhooks -j 16
}

# Runs in the container, without a network.
make_engine() {
  local source=/made/source/flutter sysroot=/made/source/sysroot tools=/made/source/tools
  local clang=$source/engine/src/flutter/buildtools/linux-x64/clang
  export DEPOT_TOOLS_UPDATE=0 DEPOT_TOOLS_METRICS=0 PATH=/made/source/depot_tools:$PATH
  # Otherwise the tools fetch a Python for each script. These are the words they want to hear for that.
  export VPYTHON_BYPASS="manually managed python not supported by chrome operations"

  rm -rf "$sysroot" "$tools"
  mkdir -p "$sysroot" "$tools"/{bin,lib}
  local name kind sum link target
  while read -r name kind sum _; do
    [ "$kind" != library ] || dpkg -x "/made/downloads/$name-${sum:0:12}" "$sysroot"
  done </recipe/webos_sources.txt
  ln -s arm-linux-gnueabi/pkgconfig "$sysroot/usr/lib/pkgconfig"
  # A link that leads to the root of a TV has to stay in this folder.
  while read -r link; do
    target=$(readlink "$link")
    [[ $target != /* ]] || ln -snf "$(realpath -m --relative-to="$(dirname "$link")" "$sysroot$target")" "$link"
  done < <(find "$sysroot" -type l)
  # Flutter takes its own compiler for one from elsewhere, when it lies like this.
  for name in clang clang++ ld.lld; do ln -s "$clang/bin/$name" "$tools/bin/$name"; done
  for name in ar nm strip readelf; do ln -s "$clang/bin/llvm-$name" "$tools/bin/arm-linux-gnueabi-$name"; done
  ln -s "$clang/lib/clang" "$tools/lib/clang"
  ln -s "$clang/include" "$tools/include"

  cd "$source"
  git checkout --quiet engine/src/build
  patch -p1 </recipe/webos_engine.patch
  cd engine/src
  # The TV hands floating numbers over as whole ones, and letters that the app has no font for come from the TV. Nobody who is
  # not Google can use goma and rbe.
  python3 flutter/tools/gn --target-os linux --linux-cpu arm --arm-float-abi softfp --no-goma --no-rbe --no-lto \
    --target-toolchain "$tools" --target-sysroot "$sysroot" --target-triple arm-linux-gnueabi \
    --runtime-mode release --enable-fontconfig --enable-minimal-linux --embedder-for-target --disable-desktop-embeddings \
    --no-build-embedder-examples --no-enable-unittests --target-dir webos_release
  ninja -C out/webos_release flutter_engine_library clang_x64/gen_snapshot
  rm -rf /made/engine
  mkdir /made/engine
  # Of what is known about the world's languages the small part that Flutter ships.
  cp out/webos_release/libflutter_engine.so out/webos_release/clang_x64/gen_snapshot flutter/third_party/icu/flutter/icudtl.dat /made/engine/
}

# Runs in the container, without a network.
make_program() {
  local code=/made/program-code window=src/flutter/shell/platform/linux_embedded/window
  rm -rf "$code.new"
  cp -r /made/window "$code.new"
  patch -d "$code.new" -p1 --quiet </recipe/webos_window.patch
  cp /webos/window/* "$code.new/$window/"
  cp -r /webos/runner "$code.new/everyfin"
  cp -r /webos/ndl "$code.new/everyfin/"
  mkdir "$code.new/everyfin/flutter"
  touch "$code.new/everyfin/flutter/generated_plugins.cmake"
  # Only what has changed is compiled again.
  mkdir -p "$code"
  rsync -r --links --checksum --delete --exclude=/src/third_party/wayland "$code.new/" "$code/"
  rm -rf "$code.new"

  local kit=/made/kit
  "$kit/bin/cmake" -S "$code" -B /made/program-build -G Ninja -DCMAKE_MAKE_PROGRAM="$kit/bin/ninja" \
    -DCMAKE_TOOLCHAIN_FILE="$kit/share/buildroot/toolchainfile.cmake" -DWaylandScannerExec="$kit/bin/wayland-scanner" \
    -DCMAKE_BUILD_TYPE=Release -DFLUTTER_RELEASE=ON -DUSER_PROJECT_PATH=everyfin -DFLUTTER_ENGINE_LIBRARY=/made/engine/libflutter_engine.so \
    -DWAYLAND_PROTOCOLS_DATADIR=/made/wayland-protocols -DWEBOS_PROTOCOLS=/made/webos-protocols/protocol \
    -DCMAKE_CXX_FLAGS="-include cstdint -ffunction-sections -fdata-sections -fvisibility=hidden"
  "$kit/bin/ninja" -C /made/program-build
  mkdir -p /made/program
  "$kit/bin/arm-webos-linux-gnueabi-strip" -o /made/program/everyfin /made/program-build/everyfin
}

if [ "${IN_CONTAINER:-}" = yes ]; then
  "$@"
  exit
fi

source "$(dirname "$0")/../env.sh"
recipe=$root/tool/toolchain
made=$webos_engine_root
what=${1:-all}
sums=$recipe/webos_engine.sha256
if [ "${FOR_WEBOS_4:-}" = yes ]; then
  sums=$recipe/webos_4_engine.sha256
  mkdir -p "$made/recipe"
  cp "$recipe"/{webos_engine.sh,webos.Dockerfile,webos_window.patch} "$made/recipe/"
  cat "$recipe"/{webos_engine,webos_4_engine}.patch >"$made/recipe/webos_engine.patch"
  { grep -vE '^[^#]+ library ' "$recipe/webos_sources.txt"; cat "$recipe/webos_4_libraries.txt"; } >"$made/recipe/webos_sources.txt"
  recipe=$made/recipe
fi

# What the engine depends on, and nothing else.
key=$({
  sed -n '/^fetch_flutter() {/,/^}/p; /^make_engine() {/,/^}/p' "$recipe/webos_engine.sh"
  cat "$recipe/webos_engine.patch"
  grep -E '^[^#]+ (code|library) ' "$recipe/webos_sources.txt"
  echo "$flutter_commit"
} | sha256sum | cut -c1-16)
[ "$what" != key ] || { echo "$key"; exit; }

run() {
  local network=$1; shift
  docker run --rm --user "$(id -u):$(id -g)" --network "$network" --memory "${BUILD_MEMORY:-16g}" --cpus "${BUILD_CPUS:-$(nproc)}" \
    -e HOME=/tmp -e IN_CONTAINER=yes -e FLUTTER_COMMIT="$flutter_commit" \
    -v "$made:/made" -v "$recipe:/recipe:ro" -v "$root/apps/client/webos:/webos:ro" "$webos_image" bash /recipe/webos_engine.sh "$@"
}

# Brings the engine from GitHub, or says no where it has to be made here.
fetch_engine() {
  local new=$made/engine.new answer
  [ "${FROM_SOURCE:-}" != yes ] || return 1
  rm -rf "$new"
  mkdir "$new"
  answer=$(curl -sSL --retry 3 -o "$new/packed" -w '%{http_code}' \
    "https://github.com/zackpollard/everyfin/releases/download/webos-engine-$key/webos-engine.tar.xz") || answer="nothing, or only a part of it"
  case $answer in
    200) ;;
    404) echo "GitHub has no engine for LG TVs called $key, so it is made here from its source"; return 1 ;;
    *) echo "The engine for LG TVs did not come from GitHub, which answered: $answer. Is there a network? Making it here needs one as well"; exit 1 ;;
  esac

  tar -xJf "$new/packed" -C "$new" engine/{libflutter_engine.so,icudtl.dat,gen_snapshot}
  (cd "$new" && sha256sum --check --quiet "$sums") || {
    echo "What came from GitHub is not the engine that ${sums##*/} describes, so none of it is used. FROM_SOURCE=yes makes it here"
    exit 1
  }
  rm -rf "$made/engine"
  mv "$new/engine" "$made/engine"
  rm -rf "$new"
}

mkdir -p "$made/downloads"
if [ "$what" = all ]; then
  docker build -t "$webos_image" -f "$recipe/webos.Dockerfile" "$recipe"
  if [ "${FROM_SOURCE:-}" = yes ] || [ "$(cat "$made/engine/key" 2>/dev/null)" != "$key" ]; then
    if ! fetch_engine; then
      mkdir -p "$made/source"
      run bridge fetch code library
      run bridge fetch_flutter
      run none make_engine
      [ "${KEEP_SOURCE:-}" = yes ] || rm -rf "$made/source"
    fi
    echo "$key" >"$made/engine/key"
  fi
  run bridge fetch archive
fi
[ -d "$made/engine" ] && [ -d "$made/kit" ] || { echo "$made has no engine. tool/setup.sh webos makes it."; exit 1; }
run none make_program
(cd "$made" && sha256sum engine/{libflutter_engine.so,icudtl.dat,gen_snapshot} program/everyfin)
(cd "$made" && sha256sum --check --quiet "$sums") || {
  echo "This is another engine than the one that was looked at. If you changed something about it, write the new checksums down there."
  exit 1
}
