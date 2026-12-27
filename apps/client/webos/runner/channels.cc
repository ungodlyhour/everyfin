#include "channels.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>

#include <functional>
#include <map>
#include <utility>
#include <variant>
#include <vector>

#include "flutter/shell/platform/common/json_method_codec.h"
#include "flutter/shell/platform/linux_embedded/window/webos_window.h"
#include "rapidjson/stringbuffer.h"
#include "rapidjson/writer.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Json = rapidjson::Document;

/// Left, top, width and height.
constexpr size_t kSides = 4;

std::string Write(const rapidjson::Value& value) {
  rapidjson::StringBuffer text;
  rapidjson::Writer<rapidjson::StringBuffer> writer(text);
  value.Accept(writer);
  return text.GetString();
}

/// What cannot be read counts as nothing.
Json Read(const char* text) {
  Json json;
  json.Parse(text ? text : "null");
  if (json.HasParseError()) {
    json.SetNull();
  }
  return json;
}

const EncodableValue& Find(const EncodableMap& map, const char* name) {
  static const EncodableValue nothing;
  const auto found = map.find(EncodableValue(name));
  return found == map.end() ? nothing : found->second;
}

std::string GetText(const EncodableMap& map, const char* name) {
  const auto* text = std::get_if<std::string>(&Find(map, name));
  return text ? *text : "";
}

std::vector<int> GetArea(const EncodableMap& map, const char* name) {
  std::vector<int> area;
  if (const auto* sides = std::get_if<EncodableList>(&Find(map, name))) {
    for (const auto& side : *sides) {
      area.push_back(static_cast<int>(side.LongValue()));
    }
  }
  area.resize(kSides);
  return area;
}

/// Has the channel give what comes for it to `into`, for as long as somebody in Dart listens.
template <typename T>
void Follow(flutter::EventChannel<T>& channel, std::unique_ptr<flutter::EventSink<T>>& into,
            std::function<void()> on_begin) {
  channel.SetStreamHandler(std::make_unique<flutter::StreamHandlerFunctions<T>>(
      [&into, on_begin](const T*, std::unique_ptr<flutter::EventSink<T>>&& events) {
        into = std::move(events);
        on_begin();
        return nullptr;
      },
      [&into](const T*) {
        into = nullptr;
        return nullptr;
      }));
}

}  // namespace

Channels::Channels(flutter::BinaryMessenger* messenger, Bus& bus)
    : bus_(bus),
      questions_(messenger, "everyfin/bus", &flutter::JsonMethodCodec::GetInstance()),
      answers_(messenger, "everyfin/bus/answers", &flutter::JsonMethodCodec::GetInstance()),
      film_windows_(messenger, "everyfin/film_windows", &flutter::StandardMethodCodec::GetInstance()),
      starts_(messenger, "everyfin/starts", &flutter::StandardMethodCodec::GetInstance()) {
  questions_.SetMethodCallHandler([this](const auto& call, auto result) { OnQuestion(call, std::move(result)); });
  film_windows_.SetMethodCallHandler([this](const auto& call, auto result) { OnFilmWindow(call, std::move(result)); });
  Follow(answers_, on_answer_, [] {});
  Follow(starts_, on_start_, [this] {
    for (const auto& parameters : std::exchange(early_starts_, {})) {
      OnStart(parameters);
    }
  });
}

void Channels::OnStart(const std::string& parameters) {
  if (!on_start_) {
    early_starts_.push_back(parameters);
    return;
  }

  on_start_->Success(EncodableValue(parameters));
}

void Channels::OnQuestion(const flutter::MethodCall<Json>& call, std::unique_ptr<flutter::MethodResult<Json>> result) {
  const Json* asked = call.arguments();
  const bool is_followed = call.method_name() == "follow";
  if (!is_followed && call.method_name() != "ask") {
    return result->NotImplemented();
  }
  if (!asked || !asked->IsObject() || !asked->HasMember("address") || !asked->HasMember("question")) {
    return result->Error("no_question", "Without an address and a question there is nothing to ask");
  }

  const std::string address = (*asked)["address"].GetString();
  const std::string question = Write((*asked)["question"]);
  if (!is_followed) {
    // The bus wants to keep a copy of who listens, and there is one result.
    std::shared_ptr<flutter::MethodResult<Json>> waiting = std::move(result);
    const std::string refusal =
        bus_.Ask(address, question, false, [waiting](const char* answer) { waiting->Success(Read(answer)); });
    if (!refusal.empty()) {
      waiting->Error("refused", refusal);
    }
    return;
  }

  const int number = asked->HasMember("number") ? (*asked)["number"].GetInt() : 0;
  const std::string refusal = bus_.Ask(address, question, true, [this, number](const char* answer) {
    if (on_answer_) {
      Json told(rapidjson::kObjectType);
      const Json read = Read(answer);
      told.AddMember("number", number, told.GetAllocator());
      told.AddMember("answer", rapidjson::Value(read, told.GetAllocator()), told.GetAllocator());
      on_answer_->Success(told);
    }
  });
  refusal.empty() ? result->Success() : result->Error("refused", refusal);
}

void Channels::OnFilmWindow(const flutter::MethodCall<EncodableValue>& call,
                            std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  auto& window = flutter::WebosWindow::Get();
  if (call.method_name() == "open") {
    const std::string name = window.OpenFilmWindow();
    return name.empty() ? result->Error("no_window", "The TV made no window") : result->Success(EncodableValue(name));
  }

  const auto* asked = std::get_if<EncodableMap>(call.arguments());
  if (asked && call.method_name() == "place") {
    window.PlaceFilmWindow(GetText(*asked, "name"), GetArea(*asked, "part").data(), GetArea(*asked, "place").data());
    result->Success();
  } else if (asked && call.method_name() == "close") {
    window.CloseFilmWindow(GetText(*asked, "name"));
    result->Success();
  } else {
    result->NotImplemented();
  }
}
