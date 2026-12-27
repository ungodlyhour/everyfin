#include "flutter/shell/platform/linux_embedded/window/wake.h"

#include <sys/eventfd.h>

namespace flutter {

Wake& Wake::Get() {
  static Wake& wake = *new Wake;
  return wake;
}

Wake::Wake() : file_(eventfd(0, EFD_NONBLOCK | EFD_CLOEXEC)) {}

void Wake::Ring() { eventfd_write(file_, 1); }

void Wake::Clear() {
  eventfd_t rung;
  eventfd_read(file_, &rung);
}

}  // namespace flutter
