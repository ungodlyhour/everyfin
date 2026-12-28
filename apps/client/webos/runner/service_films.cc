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
      film->second.state = State::kTold;
    }
  }
  return id;
}

void ServiceFilms::OnAnswer(Bus& bus, const std::string& address, const std::string& id,
                            const rapidjson::Value& answer) {
  const bool is_said = answer.IsObject() && answer.HasMember("returnValue");
  const std::string named = ReadId(answer);
  if (address == kLoad) {
    coming_--;
    if (!named.empty() && !(is_said && answer["returnValue"].IsFalse())) {
      there_[&bus] = {named};
    }
    return;
  }

  const auto film = Find(bus, id);
  if (film == there_.end()) {
    return;
  }

  const bool is_yes = is_said && answer["returnValue"].IsTrue();
  // It only says no to that where it has no such film.
  const bool is_unknown = address == kUnload && !is_yes && named == id;
  if (is_unknown || (answer.IsObject() && answer.HasMember("unloadCompleted"))) {
    there_.erase(film);
  } else if (address == kUnload) {
    film->second.state = is_yes ? State::kLeaving : State::kThere;
  }
}

std::map<Bus*, ServiceFilms::Film>::iterator ServiceFilms::Find(Bus& bus, const std::string& id) {
  const auto film = there_.find(&bus);
  return film != there_.end() && film->second.id == id ? film : there_.end();
}

void ServiceFilms::End() {
  const auto begin = std::chrono::steady_clock::now();
  std::set<std::string> told;
  while (coming_ > 0 || !there_.empty()) {
    const auto waited = std::chrono::steady_clock::now() - begin;
    if (waited > kEndLimit) {
      return;
    }

    for (auto& [bus, film] : there_) {
      if (film.state == State::kThere && told.insert(film.id).second) {
        film.state = State::kTold;
        bus->Ask(kUnload, "{\"mediaId\":\"" + film.id + "\"}", Answers::kOne,
                 [this, bus = bus, id = film.id](const char* said) {
                   rapidjson::Document answer;
                   OnAnswer(*bus, kUnload, id, answer.Parse(said));
                 });
      }
      if (film.state != State::kLeaving && waited > kEndLimit / 2) {
        bus->ForgetAll();
      }
    }
    Bus::HandOn();
    std::this_thread::sleep_for(kNap);
  }
}
