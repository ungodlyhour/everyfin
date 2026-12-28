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

/// The service itself names the film in every answer, also in a no. The bus does not, nor does silence.
std::string ReadId(const rapidjson::Value& said) {
  const bool is_named = said.IsObject() && said.HasMember("mediaId") && said["mediaId"].IsString();
  return is_named ? said["mediaId"].GetString() : "";
}

}  // namespace

std::string ServiceFilms::OnQuestion(Bus& bus, const std::string& address, const rapidjson::Value& question) {
  const std::string id = ReadId(question);
  if (address == kLoad) {
    coming_++;
  } else if (address == kUnload) {
    if (const auto film = Find(bus, id); film != there_.end()) {
      film->second.is_leaving = true;
    }
  }
  return id;
}

void ServiceFilms::OnAnswer(Bus& bus, const std::string& address, const std::string& id,
                            const rapidjson::Value& answer) {
  const bool is_yes = answer.IsObject() && answer.HasMember("returnValue") && answer["returnValue"].IsTrue();
  const std::string named = ReadId(answer);
  if (address == kLoad) {
    coming_--;
    if (is_yes && !named.empty()) {
      there_[&bus] = {named, false};
    }
    return;
  }

  const auto film = Find(bus, id);
  if (film == there_.end()) {
    return;
  }

  // It only says no to that where it has no such film.
  const bool is_unknown = address == kUnload && !is_yes && !named.empty();
  if (is_unknown || (answer.IsObject() && answer.HasMember("unloadCompleted"))) {
    there_.erase(film);
  } else if (address == kUnload) {
    film->second.is_leaving = is_yes;
  }
}

std::map<Bus*, ServiceFilms::Film>::iterator ServiceFilms::Find(Bus& bus, const std::string& id) {
  const auto film = there_.find(&bus);
  return film != there_.end() && film->second.id == id ? film : there_.end();
}

void ServiceFilms::End() {
  const auto limit = std::chrono::steady_clock::now() + kEndLimit;
  std::set<Bus*> told;
  while ((coming_ > 0 || !there_.empty()) && std::chrono::steady_clock::now() < limit) {
    for (auto& [bus, film] : there_) {
      if (!film.is_leaving && told.insert(bus).second) {
        film.is_leaving = true;
        bus->Ask(kUnload, "{\"mediaId\":\"" + film.id + "\"}", Answers::kOne,
                 [this, bus = bus, id = film.id](const char* said) {
                   rapidjson::Document answer;
                   OnAnswer(*bus, kUnload, id, answer.Parse(said));
                 });
      }
    }
    Bus::HandOn();
    std::this_thread::sleep_for(kNap);
  }
}
