# What the app for LG TVs is built with, see webos_engine.sh, which fetches the compiler itself. For the way with LG's kit
# (WITH_LG_KIT in tool/build_webos.sh) its installer wants this language; the kit is not in here, because everyone has to accept its
# licence themselves.
FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ca-certificates curl file git make ninja-build patch pkg-config python3 rsync unzip xz-utils \
    locales \
    && locale-gen en_US.UTF-8 \
    && rm -rf /var/lib/apt/lists/*
# ares packs the app and brings it to a TV.
RUN curl -fsSL https://nodejs.org/dist/v22.24.0/node-v22.24.0-linux-x64.tar.xz -o /tmp/node.tar.xz \
    && echo "d97f6cf3dcda8aac8401ffc168b0e6b6debb387a10816752e40e4bc88de33fa2  /tmp/node.tar.xz" | sha256sum -c \
    && tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 \
    && curl -fsSL https://registry.npmjs.org/@webos-tools/cli/-/cli-3.2.6.tgz -o /tmp/ares.tgz \
    && echo "$(echo VkCV8oBycgd0UTT3n8xOCUKjzIFaJM5MzJWr9BqmHfplUemtMsTBx+1GNOyxio6Ky1mj/iyqAUx4VcUy2nQu3Q== | base64 -d | od -An -v -tx1 | tr -d ' \n')  /tmp/ares.tgz" | sha512sum -c \
    && npm install --global --no-audit --no-fund /tmp/ares.tgz \
    && rm -rf /tmp/node.tar.xz /tmp/ares.tgz /root/.npm
