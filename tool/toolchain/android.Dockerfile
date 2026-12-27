# What the app for Android is built with. Google's own tools come from Google, and whoever builds this image accepts its
# licence for them: https://developer.android.com/studio/terms
FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ca-certificates curl git openjdk-21-jdk-headless unzip xz-utils \
    && rm -rf /var/lib/apt/lists/*
ENV ANDROID_HOME=/opt/android-sdk
WORKDIR $ANDROID_HOME
# The versions Flutter asks for. The NDK only takes the names of functions out of the libraries, and with the last one Flutter
# looks through what it has made for a shop.
RUN fetch() { \
      curl -fsSL --retry 3 -o /tmp/part.zip "https://dl.google.com/android/repository/$1" \
        && echo "$2  /tmp/part.zip" | sha256sum -c - \
        && unzip -q /tmp/part.zip -d /tmp/part && mkdir -p "$(dirname "$3")" && mv /tmp/part/* "$3" \
        && rm -r /tmp/part /tmp/part.zip; \
    } \
    && fetch platform-37.0_r02.zip 840b23e827f96e64aea4c89a1194aac3dc5f6bad37edb231c5c795d890330e8d platforms/android-37.0 \
    && fetch build-tools_r36_linux.zip 5d9ac77fb6ff43d9da518a337b4fcf8f9097113df531d99ccefe80ef7ce8250b build-tools/36.0.0 \
    && fetch android-ndk-r28c-linux.zip dfb20d396df28ca02a8c708314b814a4d961dc9074f9a161932746f815aa552f ndk/28.2.13676358 \
    && fetch commandlinetools-linux-17093898_latest.zip c71a5ad028f8cd0ed744b0876beb0007f93d082a7ba3e215685bb2b6420da9d3 cmdline-tools/latest \
    && mkdir licenses
# Google's tool for fetching these writes one beside each. Since Android 17 Gradle finds none without it, as the number has a dot.
COPY android_platform.xml platforms/android-37.0/package.xml
# Google's own tool for what its shop gets: it says what is in a bundle, and makes out of it the files that a device would get.
RUN curl -fsSL --retry 3 -o /opt/bundletool.jar https://github.com/google/bundletool/releases/download/1.18.3/bundletool-all-1.18.3.jar \
    && echo "a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29  /opt/bundletool.jar" | sha256sum -c -
