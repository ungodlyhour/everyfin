#pragma once

#include <cstdint>
#include <functional>
#include <map>
#include <string>
#include <vector>

struct LSHandle;

/// What somebody wants to hear of a question.
enum class Answers {
  /// One, or after a minute that there is none.
  kOne,
  /// One, however late it comes.
  kOneAtLast,
  /// All that there are, until `Forget`.
  kAll,
};

/// The bus of the TV, on which programs ask its services. Whatever is said there is heard on the main thread, in
/// `HandOn`.
class Bus {
 public:
  using Listener = std::function<void(const char* answer)>;

  /// Joins under the first of the names that the TV lets it have. Writes down why, when it does not. An empty one is
  /// for joining without a name.
  void Join(const std::vector<std::string>& names);

  /// Asks a service, in JSON. Gives why not, when the question does not even reach the bus, and nothing when it does.
  /// Whoever wants all answers, and to end that, has it given a `number`.
  std::string Ask(const std::string& address, const std::string& question, Answers wanted, Listener on_answer,
                  int number = 0);

  /// Nobody wants to hear more of what was followed with that number. The service hears of it.
  void Forget(int number);

  /// The same for all that was followed with a number.
  void ForgetAll();

  /// What has been said since the last time, on this and all others, goes to who asked.
  static void HandOn();

 private:
  LSHandle* handle_ = nullptr;
  /// What was followed with a number, by that, and which question it was of all.
  std::map<int, uintptr_t> followed_;
};
