#include "flutter/shell/platform/linux_embedded/window/languages.h"

#include <sstream>

namespace flutter {

Language ReadLanguage(const std::string& name) {
  constexpr size_t kScript = 4;
  Language read;
  std::istringstream parts(name);
  std::string part;
  std::getline(parts, read.language, '-');
  while (std::getline(parts, part, '-')) {
    // "419" is Latin America. Longer ones and further ones are finer points of a language.
    if (part.size() == kScript && read.script.empty() && read.country.empty()) {
      read.script = part;
    } else if ((part.size() == 2 || part.size() == 3) && read.country.empty()) {
      read.country = part;
    }
  }
  return read;
}

}  // namespace flutter
