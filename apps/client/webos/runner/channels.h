#pragma once

#include <flutter/binary_messenger.h>
#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/method_channel.h>

#include <map>
#include <memory>
#include <string>
#include <vector>

#include "bus.h"
#include "rapidjson/document.h"
#include "service_films.h"

/// What the app in Dart asks the program around it for, and what it hears from there: `TvServices`, `FilmWindow` and
/// `WebosLinks`.
class Channels {
 public:
  Channels(flutter::BinaryMessenger* messenger, Bus& bus);

  /// Somebody has started the app again, while it runs. The TV says with what, in JSON.
  void OnStart(const std::string& said);

  /// Before the window goes away. See `ServiceFilms`.
  void EndFilms() { service_films_.End(); }

 private:
  /// The app has the bus as itself, and once more for each other name that Dart asks under.
  Bus& FindBus(const rapidjson::Document& asked);

  void OnQuestion(const flutter::MethodCall<rapidjson::Document>& call,
                  std::unique_ptr<flutter::MethodResult<rapidjson::Document>> result);
  /// What a service says to who follows it with that number.
  void Tell(int number, const rapidjson::Document& answer);
  void OnFilmWindow(const flutter::MethodCall<flutter::EncodableValue>& call,
                    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  Bus& bus_;
  std::map<std::string, Bus> named_buses_;
  ServiceFilms service_films_;
  flutter::MethodChannel<rapidjson::Document> questions_;
  flutter::EventChannel<rapidjson::Document> answers_;
  flutter::MethodChannel<flutter::EncodableValue> film_windows_;
  flutter::EventChannel<flutter::EncodableValue> starts_;
  std::unique_ptr<flutter::EventSink<rapidjson::Document>> on_answer_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> on_start_;
  /// Nobody in Dart listens at first, and may still be looking for the server when somebody opens the app again.
  std::vector<std::string> early_starts_;
};
