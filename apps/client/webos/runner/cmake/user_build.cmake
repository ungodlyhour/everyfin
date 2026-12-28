# What of the program is ours. The rest is Sony's window code, with the files in webos/window and tool/toolchain/webos_window.patch.
set(TARGET everyfin)
set(BACKEND_TYPE WAYLAND)
set(USER_APP_SRCS
  everyfin/bus.cc
  everyfin/channels.cc
  everyfin/data_folder.cc
  everyfin/development_log.cc
  everyfin/ending.cc
  everyfin/everyfin.cc
  everyfin/films.cc
  everyfin/plane.cc
  everyfin/service_films.cc
  everyfin/start.cc
  everyfin/waiting.cc
)
set(USER_APP_INCLUDE_DIRS
  src/client_wrapper/include
  src/flutter/shell/platform/common/client_wrapper
  src/flutter/shell/platform/common/client_wrapper/include
  src/flutter/shell/platform/common/client_wrapper/include/flutter
  src/flutter/shell/platform/common/public
  src/flutter/shell/platform/linux_embedded/public
  everyfin
  everyfin/ndl
  ${CMAKE_SYSROOT}/usr/include/glib-2.0
  ${CMAKE_SYSROOT}/usr/lib/glib-2.0/include
  ${CMAKE_SYSROOT}/usr/include/luna-service2
)
# All of these are on a TV already. The libraries of the compiler are not, or older ones.
set(USER_APP_LIBRARIES glib-2.0 luna-service2 PmLogLib dl pthread)
set(CMAKE_EXE_LINKER_FLAGS "${CMAKE_EXE_LINKER_FLAGS} -static-libstdc++ -static-libgcc -Wl,-rpath,'$ORIGIN/lib' \
-Wl,-z,origin -Wl,--gc-sections -Wl,--as-needed -Wl,--allow-shlib-undefined")
# Dart finds the functions of films.cc and plane.cc by their names.
set(CMAKE_ENABLE_EXPORTS ON)
