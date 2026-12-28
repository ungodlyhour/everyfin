// What bus.cc and service_films.cc make of what the bus of an LG TV says, and of what it does not say.
// tool/test_webos_program.sh compiles it for this computer and runs it, with this in place of the bus and its clock.
#include "bus.h"

#include <glib.h>
#include <lunaservice.h>

#include <cstdio>
#include <map>
#include <string>
#include <utility>
#include <vector>

#ifdef HAS_JSON
#include "service_films.h"
#endif

struct LSHandle {};
struct LSMessage {
  std::string text;
};

namespace {

int failures = 0;

#define EXPECT(is_so)                                                   \
  if (!(is_so)) {                                                       \
    failures++;                                                         \
    fprintf(stderr, "%s:%d: not so: %s\n", __FILE__, __LINE__, #is_so); \
  }

struct Call {
  std::string address, question;
  LSFilterFunc on_answer;
  void* data;
  bool is_cancelled = false;
};
struct Clock {
  guint due;
  GSourceFunc act;
  void* data;
};

std::vector<Call> calls;
std::map<guint, Clock> clocks;
guint now = 0, clock_count = 0;
/// The bus knows no such question, and may still have an answer to it on its way.
bool refuses_to_cancel = false;
/// What a service answers at once, by its address.
std::map<std::string, std::string> answers;
size_t answered = 0;

/// The bus has one more answer to a question, counted from 0.
void Answer(size_t call, const std::string& text) {
  LSMessage message{text};
  // Whoever hears may ask something, which moves the calls.
  const auto [on_answer, data] = std::pair(calls[call].on_answer, calls[call].data);
  on_answer(nullptr, &message, data);
}

void Pass(guint seconds) {
  now += seconds;
  for (auto clock = clocks.begin(); clock != clocks.end();) {
    if (clock->second.due > now) {
      ++clock;
      continue;
    }

    const Clock due = clock->second;
    clock = clocks.erase(clock);
    due.act(due.data);
  }
}

/// A TV that was just switched on, and an app on its bus.
Bus Begin() {
  calls.clear();
  clocks.clear();
  answers.clear();
  answered = 0;
  refuses_to_cancel = false;
  Bus bus;
  bus.Join({"org.everyfin"});
  return bus;
}

Bus::Listener WriteTo(std::vector<std::string>& heard) {
  return [&heard](const char* answer) { heard.push_back(answer); };
}

void TestOneAnswer() {
  Bus bus = Begin();
  std::vector<std::string> heard;
  EXPECT(bus.Ask("luna://a/read", "{}", Answers::kOne, WriteTo(heard)).empty());
  Answer(0, "yes");
  Pass(100);
  EXPECT(heard == std::vector<std::string>{"yes"});
}

void TestAllAnswersUntilNobodyWantsMore() {
  Bus bus = Begin();
  std::vector<std::string> heard;
  bus.Ask("luna://a/read", "{}", Answers::kAll, WriteTo(heard), 7);
  Answer(0, "on");
  Pass(100);
  Answer(0, "off");
  bus.Forget(7);
  EXPECT(calls[0].is_cancelled);
  EXPECT((heard == std::vector<std::string>{"on", "off"}));
}

void TestAnAnswerAfterThatIsNobodys() {
  Bus bus = Begin();
  refuses_to_cancel = true;
  std::vector<std::string> heard;
  bus.Ask("luna://a/read", "{}", Answers::kAll, WriteTo(heard), 7);
  bus.Forget(7);
  Answer(0, "on");
  EXPECT(heard.empty());
}

void TestAnAnswerAfterAMinuteIsNobodys() {
  Bus bus = Begin();
  refuses_to_cancel = true;
  std::vector<std::string> heard;
  bus.Ask("luna://a/read", "{}", Answers::kOne, WriteTo(heard));
  Pass(60);
  EXPECT(heard.size() == 1 && heard[0].find("No answer") != std::string::npos);
  Answer(0, "yes");
  EXPECT(heard.size() == 1);
}

void TestAnAnswerForWhichSomebodyWaits() {
  Bus bus = Begin();
  std::vector<std::string> heard;
  bus.Ask("luna://a/read", "{}", Answers::kOneAtLast, WriteTo(heard));
  Pass(100000);
  EXPECT(heard.empty() && !calls[0].is_cancelled);
  Answer(0, "yes");
  EXPECT(heard == std::vector<std::string>{"yes"});
}

void TestWhoHearsMayWantNoMore() {
  Bus bus = Begin();
  std::string last;
  bus.Ask("luna://a/read", "{}", Answers::kAll,
          [&bus, &last](const char* answer) {
            bus.Forget(7);
            last = answer;
          },
          7);
  Answer(0, "on");
  Answer(0, "off");
  EXPECT(last == "on");
}

#ifdef HAS_JSON
constexpr char kLoad[] = "luna://com.webos.media/load";
constexpr char kSubscribe[] = "luna://com.webos.media/subscribe";
constexpr char kUnload[] = "luna://com.webos.media/unload";

rapidjson::Document Read(const std::string& text) {
  rapidjson::Document json;
  json.Parse(text.c_str());
  return json;
}

/// The question goes by and is answered, as in channels.cc.
void GoBy(ServiceFilms& films, Bus& bus, const std::string& address, const std::string& question,
          const std::string& answer) {
  const std::string film = films.OnQuestion(bus, address, Read(question));
  films.OnAnswer(bus, address, film, Read(answer));
}

std::vector<std::string> FindUnloads() {
  std::vector<std::string> found;
  for (const auto& call : calls) {
    if (call.address == kUnload) {
      found.push_back(call.question);
    }
  }
  return found;
}

void TestFilmsGoWithTheApp() {
  Bus bus = Begin();
  ServiceFilms films;
  GoBy(films, bus, kLoad, "{}", R"({"returnValue":true,"mediaId":"_1"})");
  // The service only says no to that where it has no such film.
  answers[kUnload] = R"({"returnValue":false,"mediaId":"_1"})";
  films.End();
  EXPECT(FindUnloads() == std::vector<std::string>{R"({"mediaId":"_1"})"});
}

void TestALateWordLeavesTheNextFilmAlone() {
  Bus bus = Begin();
  ServiceFilms films;
  GoBy(films, bus, kLoad, "{}", R"({"returnValue":true,"mediaId":"_1"})");
  const std::string first = films.OnQuestion(bus, kUnload, Read(R"({"mediaId":"_1"})"));
  films.OnAnswer(bus, kSubscribe, first, Read(R"({"unloadCompleted":{"mediaId":"_1"}})"));
  GoBy(films, bus, kLoad, "{}", R"({"returnValue":true,"mediaId":"_2"})");
  films.OnAnswer(bus, kUnload, first, Read(R"({"returnValue":false,"mediaId":"_1"})"));
  films.OnAnswer(bus, kSubscribe, first, Read(R"({"unloadCompleted":{}})"));

  answers[kUnload] = R"({"returnValue":false,"mediaId":"_2"})";
  films.End();
  EXPECT(FindUnloads() == std::vector<std::string>{R"({"mediaId":"_2"})"});
}

void TestTheAppHangsUpOnAFilmThatStays(const std::string& answer) {
  Bus bus = Begin();
  ServiceFilms films;
  GoBy(films, bus, kLoad, "{}", R"({"returnValue":true,"mediaId":"_1"})");
  bus.Ask(kSubscribe, "{}", Answers::kAll, [](const char*) {}, 1);
  answers[kUnload] = answer;
  films.End();
  EXPECT(calls[0].is_cancelled);
}

void TestTheAppHearsAFilmOutThatGoes() {
  Bus bus = Begin();
  ServiceFilms films;
  GoBy(films, bus, kLoad, "{}", R"({"returnValue":true,"mediaId":"_1"})");
  bus.Ask(kSubscribe, "{}", Answers::kAll, [](const char*) {}, 1);
  answers[kUnload] = R"({"returnValue":true,"mediaId":"_1"})";
  films.End();
  EXPECT(!calls[0].is_cancelled);
}
#endif

}  // namespace

guint g_timeout_add_seconds(guint seconds, GSourceFunc act, void* data) {
  clocks[++clock_count] = {now + seconds, act, data};
  return clock_count;
}
gboolean g_source_remove(guint number) { return static_cast<gboolean>(clocks.erase(number)); }
GMainContext* g_main_context_default() { return nullptr; }
gboolean g_main_context_iteration(GMainContext*, gboolean) {
  while (answered < calls.size()) {
    const size_t call = answered++;
    if (const auto answer = answers.find(calls[call].address); answer != answers.end() && !answer->second.empty()) {
      Answer(call, answer->second);
      return 1;
    }
  }
  return FALSE;
}

bool LSErrorInit(LSError* error) {
  error->message = nullptr;
  return true;
}
void LSErrorFree(LSError*) {}
bool LSRegister(const char*, LSHandle** handle, LSError*) {
  static LSHandle only;
  *handle = &only;
  return true;
}
bool LSGmainContextAttach(LSHandle*, GMainContext*, LSError*) { return true; }
bool LSCall(LSHandle*, const char* address, const char* question, LSFilterFunc on_answer, void* data,
            LSMessageToken* token, LSError*) {
  calls.push_back({address, question, on_answer, data});
  *token = calls.size();
  return true;
}
bool LSCallOneReply(LSHandle* handle, const char* address, const char* question, LSFilterFunc on_answer, void* data,
                    LSMessageToken* token, LSError* error) {
  return LSCall(handle, address, question, on_answer, data, token, error);
}
bool LSCallCancel(LSHandle*, LSMessageToken token, LSError* error) {
  if (refuses_to_cancel) {
    error->message = "Could not find call to cancel";
    return false;
  }

  return calls[token - 1].is_cancelled = true;
}
const char* LSMessageGetPayload(LSMessage* message) { return message->text.c_str(); }

int main() {
  TestOneAnswer();
  TestAllAnswersUntilNobodyWantsMore();
  TestAnAnswerAfterThatIsNobodys();
  TestAnAnswerAfterAMinuteIsNobodys();
  TestAnAnswerForWhichSomebodyWaits();
  TestWhoHearsMayWantNoMore();
#ifdef HAS_JSON
  TestFilmsGoWithTheApp();
  TestALateWordLeavesTheNextFilmAlone();
  // The bus says no in place of the service, and then nobody says anything.
  TestTheAppHangsUpOnAFilmThatStays(R"({"returnValue":false,"errorText":"Denied method call"})");
  TestTheAppHangsUpOnAFilmThatStays("");
  TestTheAppHangsUpOnAFilmThatStays(R"({"returnValue":false,"mediaId":"_2"})");
  TestTheAppHearsAFilmOutThatGoes();
#else
  puts("Left out: the films of the media service, because tool/setup.sh webos was not run");
#endif
  if (failures == 0) {
    puts("All tests of the bus passed!");
  }
  return failures;
}
