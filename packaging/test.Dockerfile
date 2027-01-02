ARG system
FROM ${system}
RUN if command -v apt-get; then \
      apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        python3 xvfb xauth xdotool libgl1-mesa-dri libegl-mesa0 ca-certificates; \
    elif command -v dnf; then \
      dnf install -y python3 xorg-x11-server-Xvfb xorg-x11-xauth xdotool mesa-dri-drivers mesa-libEGL; \
    elif command -v pacman; then \
      pacman -Syu --noconfirm python xorg-server-xvfb xorg-xauth xdotool mesa && pacman-key --init; \
    else \
      zypper --non-interactive install python3 xorg-x11-server-Xvfb xauth xdotool Mesa-dri Mesa-libEGL1; \
    fi
RUN if command -v apt-get; then apt-get install -y --no-install-recommends curl; fi
