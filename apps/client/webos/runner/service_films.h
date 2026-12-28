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
  /// The app asks this under one of its names.
  void OnQuestion(Bus& bus, const std::string& address);

  /// What a service answers to that, or says of what it follows.
  void OnAnswer(Bus& bus, const std::string& address, const rapidjson::Value& answer);

  /// Nobody hears any more what the service says of the film under that name.
  void OnForgotten(Bus& bus);

  /// Before the window goes away: a TV may freeze when a film outlives the window that shows it. Tells every film to go
  /// that nobody has told before, and waits until they are gone, but not for long.
  void End();

 private:
  struct Film {
    std::string id;
    bool is_leaving;
  };

  /// The service has one film for each name.
  std::map<Bus*, Film> there_;
  int coming_ = 0;
};
