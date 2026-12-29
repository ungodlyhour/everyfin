FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    apt-utils binutils ca-certificates createrepo-c curl dpkg-dev gnupg python3 python3-jsonschema rpm squashfs-tools
RUN mkdir /work && chmod 1777 /work
ENV HOME=/work TMPDIR=/work
WORKDIR /work
