#pragma once

#include <map>
#include <string>

#include "bus.h"
#include "rapidjson/document.h"

/// The films that the media service of the TV plays for the app. Dart asks for them over the bus
/// (`service_films.dart`), and this only listens to what goes past. So it knows which are there when the app ends in
/// the middle of one.
class ServiceFilms {
 public:
  /// The app asks this under one of its names. Gives the ID of the film that it is about, or nothing.
  std::string OnQuestion(Bus& bus, const std::string& address, const rapidjson::Value& question);

  /// What a service answers to a question about the film with that ID, or says of what it follows.
  void OnAnswer(Bus& bus, const std::string& address, const std::string& id, const rapidjson::Value& answer);

  /// Before the window goes away: a TV may freeze when a film outlives the window that shows it. Tells every film to go
  /// that nobody has told before, and waits until they are gone, but not for long. Hangs up on those that nobody lets
  /// go, because the service ends such a film as well.
  void End();

 private:
  enum class State {
    kThere,
    /// Told to go, and nobody has said anything to that.
    kTold,
    kLeaving,
  };
  struct Film {
    std::string id;
    State state = State::kThere;
  };

  /// The film with that ID, or none. Its name on the bus may have another one by now.
  std::map<Bus*, Film>::iterator Find(Bus& bus, const std::string& id);

  /// The service has one film for each name.
  std::map<Bus*, Film> there_;
  int coming_ = 0;
};
