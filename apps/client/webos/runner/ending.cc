#include "ending.h"

#include <atomic>
#include <csignal>

#include "flutter/shell/platform/linux_embedded/window/wake.h"

namespace {

std::atomic<bool> is_told_to_end = false;
static_assert(std::atomic<bool>::is_always_lock_free, "Only that may be used while a signal is handled");

}  // namespace

void FollowEnd() {
  // It is made here, because nothing may be made while a signal is handled.
  flutter::Wake::Get();
  std::signal(SIGTERM, [](int signal) {
    std::signal(signal, SIG_DFL);
    is_told_to_end = true;
    flutter::Wake::Get().Ring();
  });
}

bool IsToldToEnd() { return is_told_to_end; }
