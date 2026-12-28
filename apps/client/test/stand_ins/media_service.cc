// Stands in for the media service of an LG TV, which plays films for whoever asks over the bus. It is made together
// with one of the stand-ins for the TV's library, which has the films. This adds what is different over the bus, after
// the open version of that service (https://github.com/webosose/umediaserver), and refuses what that one refuses:
// - Only who is called com.webos.media.client.something may ask.
// - A film is known by the ID that "load" gives. Without that, or anything else that a question needs, it is a no.
// - There is one film for each name. Another "load", or no longer listening, ends the one that was there.
// - Nobody can ask it where a film is.
// Somebody's TV with webOS 5.4 also said yes to a film without a window, and then error 104.
#include <NDL/NDL_media.h>

#include <condition_variable>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <map>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

/// What a rule of ndl_media.cc says. The other library has none.
extern "C" __attribute__((weak)) int stand_in_find(const char* rule, int otherwise);

namespace {

/// Hears an answer to the question with that number, which it has to free. A question that follows a film gets many.
using Say = void (*)(unsigned long question, char* answer);

constexpr int kPlaces = 5;
constexpr char kClients[] = "com.webos.media.client.";
/// By this the library names every film.
constexpr char kAnyFilm[] = "\"mediaId\":\"m\"";

struct Question {
  std::string client, method, text;
  unsigned long number;
  Say say;
};

struct Film {
  std::string id, client;
  int place;
  /// Whoever follows it. Until somebody does, what it says is kept.
  unsigned long follower = 0;
  Say say = nullptr;
  std::vector<std::string> kept;
};

// Around the questions alone: whoever asks may hold what whoever hears waits for.
std::mutex asking;
// Somebody waits for it until the program is gone, so it is never taken down.
std::condition_variable& changed = *new std::condition_variable;
std::deque<Question> questions;
// Around all that follows.
std::mutex mutex;
// By its place.
std::map<int, Film> films;
int count = 0;

/// The value of a name anywhere in JSON, as it stands there but for the quotes of a text.
std::string Read(const std::string& json, const std::string& name) {
  size_t at = json.find("\"" + name + "\":");
  if (at == std::string::npos) {
    return "";
  }

  at += name.size() + 3;
  const bool is_text = json[at] == '"';
  const size_t end = json.find_first_of(is_text ? "\"" : ",}", at + is_text);
  return json.substr(at + is_text, end - at - is_text);
}

void Tell(const Film& film, const std::string& event) { film.say(film.follower, strdup(event.c_str())); }

void OnEvent(int place, const char* said) {
  std::lock_guard<std::mutex> lock(mutex);
  const auto found = films.find(place);
  if (found == films.end()) {
    return;
  }

  Film& film = found->second;
  std::string event = said;
  if (const size_t name = event.find(kAnyFilm); name != std::string::npos) {
    event.replace(name, strlen(kAnyFilm), "\"mediaId\":\"" + film.id + "\"");
  }
  film.say ? Tell(film, event) : film.kept.push_back(event);
  if (event.find("\"unloadCompleted\"") != std::string::npos) {
    films.erase(found);
  }
}

template <int place>
void Hear(char* event) {
  OnEvent(place, event);
}
constexpr void (*kListeners[kPlaces])(char*) = {Hear<0>, Hear<1>, Hear<2>, Hear<3>, Hear<4>};

std::string Describe(bool is_yes, const std::string& film, const std::string& reason = "") {
  return std::string("{\"returnValue\":") + (is_yes ? "true" : "false") + ",\"errorCode\":" + (is_yes ? "0" : "-1") +
         ",\"errorText\":\"" + (is_yes ? "No Error" : reason) + "\"" +
         (film.empty() ? "" : ",\"mediaId\":\"" + film + "\"") + "}";
}

/// Ends what a client has, if anything. What it says as it goes still reaches whoever follows it.
void End(const std::string& client) {
  int place = -1;
  {
    std::lock_guard<std::mutex> lock(mutex);
    for (const auto& [where, film] : films) {
      place = film.client == client ? where : place;
    }
  }
  if (place >= 0) {
    NDL_MediaSetPlayer(place);
    NDL_MediaUnload();
  }
}

std::string Load(const Question& question) {
  const std::string address = Read(question.text, "uri");
  if (address.empty() || Read(question.text, "type") != "media") {
    return Describe(false, "", "client must specify uri and type");
  }

  End(question.client);
  Film film;
  film.client = question.client;
  {
    std::lock_guard<std::mutex> lock(mutex);
    film.id = "_" + std::to_string(++count) + "Film";
    film.place = 0;
    while (films.count(film.place)) {
      film.place++;
    }
    if (film.place == kPlaces) {
      return Describe(false, "", "no room");
    }
    films[film.place] = film;
  }

  if (Read(question.text, "windowId").empty()) {
    OnEvent(film.place, "{\"error\":{\"errorCode\":104,\"errorText\":\"fail to create AVProxy\",\"mediaId\":\"m\"}}");
    return Describe(true, film.id);
  }

  NDL_MediaSetPlayer(film.place);
  NDL_MediaInit(0);
  NDL_MediaSubscribeEvents(kListeners[film.place]);
  const size_t options = question.text.find("\"payload\":");
  const bool is_there =
      NDL_MediaLoadWithOption(address.c_str(), options == std::string::npos ? "{}" : &question.text[options + 10]) == 0;
  if (!is_there) {
    std::lock_guard<std::mutex> lock(mutex);
    films.erase(film.place);
  }
  return Describe(is_there, film.id, "the pipeline did not start");
}

/// What the library has for it, which is 0 for a yes. Nobody knows a method, and none that lacks what it needs.
int Do(const std::string& method, const std::string& text, bool* is_known) {
  const auto needs = [&](const char* name) { return *is_known = !Read(text, name).empty(); };
  if (method == "play") {
    return NDL_MediaPlay();
  }
  if (method == "pause") {
    return NDL_MediaPause();
  }
  if (method == "seek" && needs("position")) {
    return NDL_MediaSeekTo(atoll(Read(text, "position").c_str()));
  }
  if (method == "setPlayRate" && needs("playRate")) {
    return NDL_MediaSetPlaybackRate(atof(Read(text, "playRate").c_str()));
  }
  if (method == "selectTrack" && needs("type") && needs("index")) {
    return NDL_MediaSelectTrack(Read(text, "type").c_str(), atoi(Read(text, "index").c_str()));
  }
  if (method == "unload") {
    return NDL_MediaUnload();
  }
  *is_known = (method == "setVolume" && needs("volume")) || (method == "setSubtitleEnable" && needs("enable")) ||
              method == "notifyForeground";
  return 0;
}

/// Everything about a film that is there already.
std::string Answer(const Question& question) {
  const std::string id = Read(question.text, question.method == "notifyForeground" ? "connectionId" : "mediaId");
  if (id.empty()) {
    return Describe(false, "", "mediaId must be specified");
  }

  int place = -1;
  {
    std::lock_guard<std::mutex> lock(mutex);
    for (auto& [where, film] : films) {
      if (film.id != id) {
        continue;
      }

      place = where;
      if (question.method == "subscribe") {
        film.follower = question.number;
        film.say = question.say;
        Tell(film, "{\"subscription\":true}");
        Tell(film, Describe(true, id));
        for (const auto& event : film.kept) {
          Tell(film, event);
        }
        film.kept.clear();
        return "";
      }
    }
  }
  if (place < 0) {
    return Describe(false, id, "there is no such media");
  }
  if (question.method == "unload" && stand_in_find && stand_in_find("unload.answer", 0) != 0) {
    return "";
  }

  NDL_MediaSetPlayer(place);
  bool is_known = true;
  const bool is_done = Do(question.method, question.text, &is_known) == 0;
  if (!is_known) {
    return Describe(false, "", "Unknown method \\\"" + question.method + "\\\" for category \\\"/\\\"");
  }
  return Describe(is_done, id, NDL_MediaGetError());
}

void Serve() {
  while (true) {
    std::unique_lock<std::mutex> lock(asking);
    changed.wait(lock, [] { return !questions.empty(); });
    const Question question = questions.front();
    questions.pop_front();
    lock.unlock();
    if (question.method.empty()) {
      End(question.client);
      continue;
    }

    const std::string answer = question.client.compare(0, strlen(kClients), kClients) != 0
                                   ? Describe(false, "", "Denied method call \\\"" + question.method + "\\\"")
                               : question.method == "load" ? Load(question)
                                                           : Answer(question);
    if (!answer.empty()) {
      question.say(question.number, strdup(answer.c_str()));
    }
  }
}

void Put(Question question) {
  std::lock_guard<std::mutex> lock(asking);
  static bool is_served = false;
  if (!is_served) {
    is_served = true;
    std::thread(Serve).detach();
  }
  questions.push_back(std::move(question));
  changed.notify_all();
}

}  // namespace

extern "C" {
/// Comes back at once. A client is a name on the bus.
__attribute__((visibility("default"))) void media_service_ask(const char* client, const char* method, const char* text,
                                                              unsigned long number, Say say) {
  Put({client, method, text, number, say});
}

/// The client no longer listens to what it followed.
__attribute__((visibility("default"))) void media_service_leave(const char* client) {
  Put({client, "", "", 0, nullptr});
}
}
