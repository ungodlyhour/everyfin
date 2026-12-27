# What tool/toolchain/dolby_vision.sh compiles with: Rust, beside Google's tools for Android, which link what it makes.
ARG ANDROID_IMAGE=everyfin-android-build
FROM $ANDROID_IMAGE
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends gcc libc6-dev \
    && rm -rf /var/lib/apt/lists/*
RUN fetch() { \
      curl -fsSL --retry 3 -o /tmp/part.tar.xz "https://static.rust-lang.org/dist/2026-12-24/$1.tar.xz" \
        && echo "$2  /tmp/part.tar.xz" | sha256sum -c - \
        && mkdir /tmp/part && tar xf /tmp/part.tar.xz -C /tmp/part --strip-components 1 \
        && /tmp/part/install.sh --prefix=/usr/local --disable-ldconfig >/dev/null \
        && rm -r /tmp/part /tmp/part.tar.xz; \
    } \
    && fetch rustc-1.101.0-x86_64-unknown-linux-gnu e4b015cbd2cc8abd44ab79e97f813e9f6053069ef1cb3093829d2f25e1a6baed \
    && fetch cargo-1.101.0-x86_64-unknown-linux-gnu 3e345d27736d3fd84da125f6d9023c493bceaa3a8a6d5007cb3988a28fbca20e \
    && fetch rust-std-1.101.0-x86_64-unknown-linux-gnu 6114df92459b012144a6cdefd7779549344a115cb145d55541a51cba7719b3b4 \
    && fetch rust-std-1.101.0-aarch64-linux-android 6ab270a5352bf2eeeda50cb0071251e311f9c53f44614b13e85c91e1b55bef71 \
    && fetch rust-std-1.101.0-armv7-linux-androideabi 8bde579dbadc6dbd5c3e161a0b067890f75cf502da14aef3de8755dca7138018 \
    && fetch rust-std-1.101.0-x86_64-linux-android 97d5ff9f85e12f79ba2fd4579940571ca28f563cd83ad639e529ba60b0ab9fca
