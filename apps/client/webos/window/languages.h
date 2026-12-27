#pragma once

#include <string>

namespace flutter {

/// The parts of a name such as "zh-Hant-TW", by which a TV calls its language. What it leaves out is empty.
struct Language {
  std::string language, script, country;
};

Language ReadLanguage(const std::string& name);

}  // namespace flutter
