#pragma once

#include <chrono>

struct wl_display;

/// Does nothing until the window system, the bus of the TV or Flutter has something for the main thread, and for no
/// longer than that. Whoever has something for it from elsewhere rings `Wake`.
void WaitForWork(wl_display* display, std::chrono::nanoseconds most);
