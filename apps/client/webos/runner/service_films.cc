#include "service_films.h"

#include <chrono>
#include <set>
#include <thread>

namespace {

constexpr char kLoad[] = "luna://com.webos.media/load";
constexpr char kUnload[] = "luna://com.webos.media/unload";
/// Longer than this, nobody waits for an app to go away.
constexpr auto kEndLimit = std::chrono::seconds(3);
constexpr auto kNap = std::chrono::milliseconds(5);

}  // namespace

void ServiceFilms::OnQuestion(Bus& bus, const std::string& address) {
  if (address == kLoad) {
    coming_++;
  } else if (address == kUnload) {
    const auto film = there_.find(&bus);
    if (film != there_.end()) {
      film->second.is_leaving = true;
    }
  }
}

void ServiceFilms::OnAnswer(Bus& bus, const std::string& address, const rapidjson::Value& answer) {
  const bool is_known = answer.IsObject();
  const bool is_yes = is_known && answer.HasMember("returnValue") && answer["returnValue"].IsTrue();
  // The service itself names the film in every answer, also in a no. The bus does not, nor does silence.
  const bool is_from_service = is_known && answer.HasMember("mediaId") && answer["mediaId"].IsString();
  if (address == kLoad) {
    coming_--;
    if (is_yes && is_from_service) {
      there_[&bus] = {answer["mediaId"].GetString(), false};
    }
  } else if (is_known && answer.HasMember("unloadCompleted")) {
    there_.erase(&bus);
  } else if (address == kUnload && !is_yes) {
    if (is_from_service) {
      // It only says no to that where it has no such film.
      there_.erase(&bus);
    } else if (const auto film = there_.find(&bus); film != there_.end()) {
      film->second.is_leaving = false;
    }
  }
}

void ServiceFilms::End() {
  const auto limit = std::chrono::steady_clock::now() + kEndLimit;
  std::set<Bus*> told;
  while ((coming_ > 0 || !there_.empty()) && std::chrono::steady_clock::now() < limit) {
    for (auto& [bus, film] : there_) {
      if (!film.is_leaving && told.insert(bus).second) {
        film.is_leaving = true;
        bus->Ask(kUnload, "{\"mediaId\":\"" + film.id + "\"}", Answers::kOne, [this, bus = bus](const char* said) {
          rapidjson::Document answer;
          OnAnswer(*bus, kUnload, answer.Parse(said));
        });
      }
    }
    Bus::HandOn();
    std::this_thread::sleep_for(kNap);
  }
}
