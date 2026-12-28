#include "flutter/shell/platform/linux_embedded/window/webos_window.h"

#include <sys/syscall.h>
#include <unistd.h>

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <type_traits>

extern "C" {
#include "wayland/protocols/webos-foreign-client-protocol.h"
#include "wayland/protocols/webos-shell-client-protocol.h"
}

namespace flutter {
namespace {

/// Where in its picture an arrow points. A TV takes these two for a sign and draws its own arrow, whatever the picture
/// is. With any other place the picture is the arrow. An empty one in place of a picture does nothing, or ends the
/// pointer for good, depending on the TV (`WebOSCoreCompositor::getCursor` in
/// https://github.com/webosose/luna-surfacemanager).
constexpr int kArrowOfTv = 255;
constexpr int kArrowIsPicture = 0;

constexpr int kSide = 1;
constexpr int kBytesOfPixel = 4;
/// `memfd_create` on ARM, and its MFD_CLOEXEC. TVs have it but for the oldest, and the C library that this is made with
/// does not know it.
constexpr long kMakeMemoryFile = 385;
constexpr unsigned kCloseOnStart = 1;
/// The TV sends the name of a film window right after it has made it.
constexpr int kMostTries = 5;

const wl_shell_surface_listener kShellListener = {
    [](void*, wl_shell_surface* window, uint32_t serial) { wl_shell_surface_pong(window, serial); },
    [](void*, wl_shell_surface*, uint32_t, int32_t, int32_t) {},
    [](void*, wl_shell_surface*) {},
};

const wl_webos_shell_surface_listener kWebosListener = {
    [](void* data, wl_webos_shell_surface*, uint32_t state) {
      if (const auto& on_seen = static_cast<WebosWindow*>(data)->on_seen) {
        on_seen(state != WL_WEBOS_SHELL_SURFACE_STATE_MINIMIZED);
      }
    },
    [](void*, wl_webos_shell_surface*, int32_t, int32_t) {},
    [](void* data, wl_webos_shell_surface*) {
      if (const auto& on_close = static_cast<WebosWindow*>(data)->on_close) {
        on_close();
      }
    },
    [](void*, wl_webos_shell_surface*, wl_array*) {},
    [](void*, wl_webos_shell_surface*, uint32_t) {},
    [](void*, wl_webos_shell_surface*, uint32_t) {},
};

const wl_webos_exported_listener kFilmListener = {
    [](void* data, wl_webos_exported*, const char* name, uint32_t) {
      if (data) {
        *static_cast<std::string*>(data) = name;
      }
    },
};

/// Something that the TV can look into as well. In a folder only on the oldest TVs: there may be none that the app can
/// write to.
int OpenShared() {
  const int memory = static_cast<int>(syscall(kMakeMemoryFile, "arrow", kCloseOnStart));
  const char* folder = getenv("HOME");
  if (memory >= 0 || !folder) {
    return memory;
  }

  std::string name = std::string(folder) + "/arrow-XXXXXX";
  const int file = mkstemp(name.data());
  if (file >= 0) {
    unlink(name.c_str());
  }
  return file;
}

}  // namespace

WebosWindow& WebosWindow::Get() {
  static WebosWindow& window = *new WebosWindow;
  return window;
}

bool WebosWindow::Take(wl_registry* registry, uint32_t name, const char* interface, uint32_t version) {
  const auto is_taken = [&](const wl_interface& wanted, auto*& into) {
    if (strcmp(interface, wanted.name) != 0) {
      return false;
    }

    into = static_cast<std::remove_reference_t<decltype(into)>>(wl_registry_bind(registry, name, &wanted, 1));
    return true;
  };
  is_taken(wl_shm_interface, memory_);
  return is_taken(wl_shell_interface, shell_) || is_taken(wl_webos_shell_interface, webos_shell_) ||
         is_taken(wl_webos_foreign_interface, foreign_);
}

void WebosWindow::Open(wl_display* display, wl_compositor* compositor, wl_surface* surface, const char* app_id) {
  display_ = display;
  compositor_ = compositor;
  surface_ = surface;
  auto* window = wl_shell_get_shell_surface(shell_, surface);
  wl_shell_surface_add_listener(window, &kShellListener, this);
  wl_shell_surface_set_toplevel(window);
  auto* webos = wl_webos_shell_get_shell_surface(webos_shell_, surface);
  wl_webos_shell_surface_add_listener(webos, &kWebosListener, this);
  wl_webos_shell_surface_set_property(webos, "appId", app_id);
  if (const char* screen = getenv("DISPLAY_ID")) {
    wl_webos_shell_surface_set_property(webos, "displayAffinity", screen);
  }
  // Without this the TV keeps the Back button for itself, and offers to end the app.
  wl_webos_shell_surface_set_property(webos, "_WEBOS_ACCESS_POLICY_KEYS_BACK", "true");
  webos_surface_ = webos;
}

void WebosWindow::ComeToFront() {
  if (!webos_surface_) {
    return;
  }

  wl_webos_shell_surface_set_state(webos_surface_, WL_WEBOS_SHELL_SURFACE_STATE_FULLSCREEN);
  wl_display_flush(display_);
}

void WebosWindow::ShowArrow(bool is_shown) {
  has_arrow_ = is_shown;
  SendArrow();
}

void WebosWindow::OnPointer(wl_pointer* pointer, uint32_t serial) {
  pointer_ = pointer;
  pointer_serial_ = serial;
  SendArrow();
}

void WebosWindow::OnPointerGone(wl_pointer* pointer) { pointer_ = pointer == pointer_ ? nullptr : pointer_; }

void WebosWindow::OnButtonsGone() {
  if (on_buttons_gone) {
    on_buttons_gone();
  }
}

void WebosWindow::SendArrow() {
  if (!pointer_ || !compositor_) {
    return;
  }

  empty_ = empty_ ? empty_ : MakeEmptyPicture();
  if (!empty_) {
    return;
  }

  arrow_ = arrow_ ? arrow_ : wl_compositor_create_surface(compositor_);
  const int place = has_arrow_ ? kArrowOfTv : kArrowIsPicture;
  wl_pointer_set_cursor(pointer_, pointer_serial_, arrow_, place, place);
  // Afterwards, because the TV only looks at the picture when a new one comes.
  wl_surface_attach(arrow_, empty_, 0, 0);
  wl_surface_damage(arrow_, 0, 0, kSide, kSide);
  wl_surface_commit(arrow_);
}

wl_buffer* WebosWindow::MakeEmptyPicture() {
  constexpr int kLine = kSide * kBytesOfPixel;
  constexpr int kSize = kLine * kSide;
  const int file = memory_ ? OpenShared() : -1;
  if (file < 0 || ftruncate(file, kSize) != 0) {
    perror("The app cannot hide the arrow");
    if (file >= 0) {
      close(file);
    }
    return nullptr;
  }

  // New files are full of zeros, and four of them are a pixel that nobody sees.
  auto* pool = wl_shm_create_pool(memory_, file, kSize);
  auto* picture = wl_shm_pool_create_buffer(pool, 0, kSide, kSide, kLine, WL_SHM_FORMAT_ARGB8888);
  wl_shm_pool_destroy(pool);
  close(file);
  return picture;
}

std::string WebosWindow::OpenFilmWindow() {
  if (!foreign_) {
    return "";
  }

  std::string name;
  auto* window = wl_webos_foreign_export_element(foreign_, surface_, WL_WEBOS_FOREIGN_WEBOS_EXPORTED_TYPE_VIDEO_OBJECT);
  wl_webos_exported_add_listener(window, &kFilmListener, &name);
  for (int time = 0; name.empty() && time < kMostTries && wl_display_roundtrip(display_) >= 0; time++) {
  }
  wl_webos_exported_set_user_data(window, nullptr);
  if (name.empty()) {
    wl_webos_exported_destroy(window);
    return "";
  }

  film_windows_[name] = window;
  return name;
}

void WebosWindow::PlaceFilmWindow(const std::string& name, const int part[4], const int place[4]) {
  const auto found = film_windows_.find(name);
  if (found == film_windows_.end()) {
    return;
  }

  const auto make = [this](const int area[4]) {
    auto* region = wl_compositor_create_region(compositor_);
    wl_region_add(region, area[0], area[1], area[2], area[3]);
    return region;
  };
  auto* from = make(part);
  auto* to = make(place);
  // The first is what the second is a part of.
  wl_webos_exported_set_crop_region(found->second, from, from, to);
  wl_region_destroy(from);
  wl_region_destroy(to);
}

void WebosWindow::CloseFilmWindow(const std::string& name) {
  const auto found = film_windows_.find(name);
  if (found != film_windows_.end()) {
    wl_webos_exported_destroy(found->second);
    film_windows_.erase(found);
  }
}

}  // namespace flutter
