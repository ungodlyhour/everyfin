#pragma once

#include <string>
#include <vector>

/// How the app is to be started.
struct Start {
  /// Of the window, in pixels.
  int width, height;
  /// For Flutter's engine, such as "enable-impeller=true".
  std::vector<std::string> switches;
  /// All that the app and the TV say to each other about the window goes into the log.
  bool has_window_log;
};

/// From `appinfo.json` in the folder of the app, and from what the TV hands the program about its start in JSON:
/// whoever starts it can add {"switches": {"enable-impeller": true}, "windowLog": true}. Null when the TV handed over
/// nothing.
Start ReadStart(const std::string& folder, const char* said);
