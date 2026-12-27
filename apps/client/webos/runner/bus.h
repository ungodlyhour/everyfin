#pragma once

#include <functional>
#include <string>

struct LSHandle;

/// The bus of the TV, on which programs ask its services. Whatever is said there is heard on the main thread, in
/// `HandOn`.
class Bus {
 public:
  using Listener = std::function<void(const char* answer)>;

  /// Joins as the app with that ID. Writes down why, when the TV does not let it.
  void Join(const std::string& app_id);

  /// Asks a service, in JSON. With `is_followed` it goes on to say what changes, otherwise it answers once. Gives why
  /// not, when the question does not even reach the bus, and nothing when it does.
  std::string Ask(const std::string& address, const std::string& question, bool is_followed, Listener on_answer);

  /// What has been said since the last time goes to who asked.
  void HandOn();

 private:
  LSHandle* handle_ = nullptr;
  std::string app_id_;
};
