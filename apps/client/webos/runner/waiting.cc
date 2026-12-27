#include "waiting.h"

#include <glib.h>
#include <poll.h>
#include <wayland-client.h>

#include <algorithm>
#include <vector>

#include "flutter/shell/platform/linux_embedded/window/wake.h"

namespace {

/// Everything rings. This is for a TV on which something does not.
constexpr auto kLongest = std::chrono::seconds(1);

/// As `poll` counts, and never too early: a task that is not due yet would have it asked again and again.
int Count(std::chrono::nanoseconds time) {
  return static_cast<int>(std::chrono::ceil<std::chrono::milliseconds>(
                              std::clamp<std::chrono::nanoseconds>(time, std::chrono::nanoseconds::zero(), kLongest))
                              .count());
}

}  // namespace

void WaitForWork(wl_display* display, std::chrono::nanoseconds most) {
  // Another thread reads what the TV says as well, to draw. So whoever wants to read has to say so before waiting, and
  // if there is something in the queue already, nobody waits.
  if (wl_display_prepare_read(display) != 0) {
    return;
  }

  wl_display_flush(display);
  auto& wake = flutter::Wake::Get();
  auto* bus = g_main_context_default();
  std::vector<GPollFD> files = {
      {wl_display_get_fd(display), G_IO_IN, 0},
      {wake.file(), G_IO_IN, 0},
  };
  const size_t own = files.size();
  // In milliseconds. Without a limit it is -1.
  int limit = -1;
  if (g_main_context_acquire(bus)) {
    int priority, count = 0;
    const bool has_work = g_main_context_prepare(bus, &priority);
    do {
      files.resize(own + count);
      count = g_main_context_query(bus, priority, &limit, files.data() + own, static_cast<int>(files.size() - own));
    } while (own + count > files.size());
    limit = has_work ? 0 : limit;
    g_main_context_release(bus);
  }

  const int time = Count(most);
  g_poll(files.data(), files.size(), limit < 0 ? time : std::min(limit, time));
  if (files[0].revents) {
    wl_display_read_events(display);
  } else {
    wl_display_cancel_read(display);
  }
  if (files[1].revents) {
    wake.Clear();
  }
}
