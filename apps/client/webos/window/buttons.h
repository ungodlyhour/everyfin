#pragma once

#include <cstdint>
#include <map>
#include <optional>
#include <set>
#include <vector>

namespace flutter {

/// The buttons of a remote and of a keyboard, by their numbers in Linux, under the names that Flutter has for them.
class Buttons {
 public:
  enum class Kind { kDown, kRepeat, kUp };

  struct Press {
    Kind kind;
    uint32_t code;
    /// What it stands for, and where it is on a keyboard.
    uint64_t logical, physical;
    /// Nobody has a name for it, and it was not pressed before.
    bool is_new;
  };

  /// What the TV says of the button with that `code`. It has a `symbol` and a `character` for most of a keyboard, and
  /// for few of a remote; both are 0 without. A button that is held down comes again and again. Nothing for one that is
  /// let go and was never pressed here, and for the arrow of the TV, which nobody presses.
  std::optional<Press> Hear(uint32_t code, bool is_down, uint32_t symbol, uint32_t character);

  /// Lets go of all that is held: another app hears the rest.
  std::vector<Press> LetGo();

 private:
  struct Names {
    uint64_t logical, physical;
  };

  std::map<uint32_t, Names> held_;
  std::set<uint32_t> unknown_;
};

}  // namespace flutter
