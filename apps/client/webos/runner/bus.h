#pragma once

#include <functional>
#include <map>
#include <string>
#include <vector>

struct LSHandle;
struct BusQuestion;

/// The bus of the TV, on which programs ask its services. Whatever is said there is heard on the main thread, in
/// `HandOn`.
class Bus {
 public:
  using Listener = std::function<void(const char* answer)>;

  /// Joins under the first of the names that the TV lets it have. Writes down why, when it does not. An empty one is
  /// for joining without a name.
  void Join(const std::vector<std::string>& names);

  /// Asks a service, in JSON. With `is_followed` it goes on to say what changes, otherwise it answers once. Gives why
  /// not, when the question does not even reach the bus, and nothing when it does. Whoever wants to end what is
  /// followed has it given a `number`.
  std::string Ask(const std::string& address, const std::string& question, bool is_followed, Listener on_answer,
                  int number = 0);

  /// Nobody wants to hear more of what was followed with that number. The service hears of it. False when nothing was.
  bool Forget(int number);

  /// What has been said since the last time, on this and all others, goes to who asked.
  static void HandOn();

 private:
  LSHandle* handle_ = nullptr;
  std::map<int, BusQuestion*> followed_;
};
