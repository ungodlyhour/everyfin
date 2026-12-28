// The names and numbers of the library are after AcbAPI.h in https://github.com/webosbrew/webos-userland (Unlicense), and
// what is asked of it when is after `system_media_manager_acb.cc` in the browser for these TVs that LG has published
// (https://github.com/webosose/chromium84-temp): Copyright 2018-2020 LG Electronics, Inc., BSD-3-Clause, see
// apps/client/assets/licences/chromium.txt.
#include "plane.h"

#include <dlfcn.h>

#include <chrono>
#include <condition_variable>
#include <cstring>
#include <mutex>

namespace {

constexpr char kLibrary[] = "libAcbAPI.so.1";
constexpr int kVideo = 0;
constexpr int kMainScreen = 0;
enum App { kInFront = 1, kBehind = 2 };
constexpr int kNoFilm = 0;
/// Nobody looks at it when the whole screen is asked for.
constexpr long kWidth = 1920, kHeight = 1080;
/// A TV has said that it has given up a film a tenth of a second after it was told to.
constexpr auto kEndLimit = std::chrono::milliseconds(500);

using Hear = void (*)(long plane, long task, long event, long app, long film, const char* reply);

struct Library {
  long (*create)() = nullptr;
  bool (*initialize)(long plane, int kind, const char* app_id, Hear hear) = nullptr;
  bool (*setSinkType)(long plane, int screen) = nullptr;
  bool (*setMediaId)(long plane, const char* film) = nullptr;
  int (*setState)(long plane, int app, int film, long* task) = nullptr;
  int (*setMediaVideoData)(long plane, const char* picture, long* task) = nullptr;
  int (*setDisplayWindow)(long plane, long left, long top, long width, long height, bool is_whole, long* task) = nullptr;
  int (*finalize)(long plane) = nullptr;

  bool Open() {
    void* file = dlopen(kLibrary, RTLD_NOW);
    if (!file) {
      return false;
    }

    const auto find = [file](auto& function, const char* name) {
      function = reinterpret_cast<std::remove_reference_t<decltype(function)>>(dlsym(file, name));
      return function != nullptr;
    };
    return find(create, "AcbAPI_create") && find(initialize, "AcbAPI_initialize") &&
           find(setSinkType, "AcbAPI_setSinkType") && find(setMediaId, "AcbAPI_setMediaId") &&
           find(setState, "AcbAPI_setState") && find(setMediaVideoData, "AcbAPI_setMediaVideoData") &&
           find(setDisplayWindow, "AcbAPI_setDisplayWindow") && find(finalize, "AcbAPI_finalize");
  }
};

struct Plane {
  /// Around the calls: the app ends on another thread than the one that Dart asks on.
  std::mutex calls;
  Library tv;
  long number = 0;
  bool has_film = false;
  bool is_over = false;

  /// Around what the TV says, which it may do in the middle of a call.
  std::mutex words;
  std::condition_variable said;
  long last_task = 0;
  PlaneTell tell = nullptr;
};

/// The TV may say something until the program is gone, and so long this stays.
Plane& plane = *new Plane;

void OnWord(long, long task, long event, long, long, const char* reply) {
  std::lock_guard<std::mutex> lock(plane.words);
  plane.last_task = task;
  plane.said.notify_all();
  if (plane.tell) {
    plane.tell(task, event, strdup(reply ? reply : ""));
  }
}

/// Whoever asked is gone, and the TV may still have something to say.
void Silence() {
  std::lock_guard<std::mutex> lock(plane.words);
  plane.tell = nullptr;
}

/// The library answers with 1 for a yes.
int64_t Begin(int answer, long task) { return answer > 0 ? task : kPlaneRefused; }

template <typename Ask>
int64_t AskForTask(Ask ask) {
  std::lock_guard<std::mutex> lock(plane.calls);
  if (!plane.number) {
    return kNoPlane;
  }

  long task = 0;
  const int answer = ask(&task);
  return Begin(answer, task);
}

}  // namespace

int64_t everyfin_plane_open(const char* app_id, PlaneTell tell) {
  std::lock_guard<std::mutex> lock(plane.calls);
  if (plane.number) {
    return 0;
  }
  if (plane.is_over || !plane.tv.Open()) {
    return kNoPlane;
  }

  {
    std::lock_guard<std::mutex> words(plane.words);
    plane.tell = tell;
  }
  const long number = plane.tv.create();
  if (number && plane.tv.initialize(number, kVideo, app_id, OnWord)) {
    plane.number = number;
    return 0;
  }

  Silence();
  if (number) {
    // As LG's browser does, whatever became of the beginning.
    plane.tv.finalize(number);
  }
  return kPlaneRefused;
}

int64_t everyfin_plane_take(const char* film) {
  return AskForTask([film](long*) {
    plane.has_film = true;
    return plane.tv.setSinkType(plane.number, kMainScreen) && plane.tv.setMediaId(plane.number, film) ? 1 : -1;
  });
}

int64_t everyfin_plane_state(int32_t is_seen, int32_t film) {
  return AskForTask([is_seen, film](long* task) {
    plane.has_film = film != kNoFilm;
    return plane.tv.setState(plane.number, is_seen ? kInFront : kBehind, film, task);
  });
}

int64_t everyfin_plane_describe(const char* picture) {
  return AskForTask([picture](long* task) { return plane.tv.setMediaVideoData(plane.number, picture, task); });
}

int64_t everyfin_plane_fill() {
  return AskForTask(
      [](long* task) { return plane.tv.setDisplayWindow(plane.number, 0, 0, kWidth, kHeight, true, task); });
}

void EndPlane() {
  // Until the plane is gone Dart still runs, and would give it another film between two of these, or ask for the plane anew
  // and listen again.
  std::lock_guard<std::mutex> lock(plane.calls);
  plane.is_over = true;
  Silence();
  if (!plane.number) {
    return;
  }

  long task = 0;
  if (plane.has_film && plane.tv.setState(plane.number, kInFront, kNoFilm, &task) > 0) {
    std::unique_lock<std::mutex> words(plane.words);
    plane.said.wait_for(words, kEndLimit, [task] { return plane.last_task == task; });
  }
  plane.tv.finalize(plane.number);
  plane.number = 0;
}
