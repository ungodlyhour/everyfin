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
    for (const auto& said : std::exchange(early_starts_, {})) {
      OnStart(said);
    }
  });
}

void Channels::OnStart(const std::string& said) {
  if (!on_start_) {
    early_starts_.push_back(said);
    return;
  }

  on_start_->Success(EncodableValue(said));
}

Bus& Channels::FindBus(const Json& asked) {
  if (!asked.HasMember("name")) {
    return bus_;
  }

  const std::string name = asked["name"].GetString();
  const auto [found, is_new] = named_buses_.try_emplace(name);
  if (is_new) {
    // A TV that does not know the name may still answer somebody without one.
    found->second.Join({name, ""});
  }
  return found->second;
}

void Channels::OnQuestion(const flutter::MethodCall<Json>& call, std::unique_ptr<flutter::MethodResult<Json>> result) {
  const Json* asked = call.arguments();
  const int number = asked && asked->IsObject() && asked->HasMember("number") ? (*asked)["number"].GetInt() : 0;
  if (call.method_name() == "forget") {
    bus_.Forget(number);
    for (auto& [name, bus] : named_buses_) {
      bus.Forget(number);
    }
    return result->Success();
  }

  const bool is_followed = call.method_name() == "follow";
  const bool is_patient = asked && asked->IsObject() && asked->HasMember("isPatient");
  if (!is_followed && call.method_name() != "ask") {
    return result->NotImplemented();
  }
  if (!asked || !asked->IsObject() || !asked->HasMember("address") || !asked->HasMember("question")) {
    return result->Error("no_question", "Without an address and a question there is nothing to ask");
  }

  Bus& bus = FindBus(*asked);
  const std::string address = (*asked)["address"].GetString();
  const std::string question = Write((*asked)["question"]);
  const std::string film = service_films_.OnQuestion(bus, address, (*asked)["question"]);
  // The bus wants to keep a copy of who listens, and there is one result.
  std::shared_ptr<flutter::MethodResult<Json>> waiting = std::move(result);
  const std::string refusal = bus.Ask(
      address, question,
      is_followed  ? Answers::kAll
      : is_patient ? Answers::kOneAtLast
                   : Answers::kOne,
      [this, &bus, address, film, is_followed, number, waiting](const char* answer) {
        const Json read = Read(answer);
        service_films_.OnAnswer(bus, address, film, read);
        is_followed ? Tell(number, read) : waiting->Success(read);
      },
      number);
  if (!refusal.empty()) {
    service_films_.OnAnswer(bus, address, film, Json());
    waiting->Error("refused", refusal);
  } else if (is_followed) {
    waiting->Success();
  }
}

void Channels::Tell(int number, const Json& answer) {
  if (!on_answer_) {
    return;
  }

  Json told(rapidjson::kObjectType);
  told.AddMember("number", number, told.GetAllocator());
  told.AddMember("answer", rapidjson::Value(answer, told.GetAllocator()), told.GetAllocator());
  on_answer_->Success(told);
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
