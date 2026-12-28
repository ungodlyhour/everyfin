// What bus.cc makes of what the bus of an LG TV says, and of what it does not say.
// tool/test_webos_program.sh compiles it for this computer and runs it, with this in place of the bus and its clock.
#include "bus.h"

#include <glib.h>
#include <lunaservice.h>

#include <cstdio>
#include <map>
#include <string>
#include <utility>
#include <vector>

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

}  // namespace

guint g_timeout_add_seconds(guint seconds, GSourceFunc act, void* data) {
  clocks[++clock_count] = {now + seconds, act, data};
  return clock_count;
}
gboolean g_source_remove(guint number) { return static_cast<gboolean>(clocks.erase(number)); }
GMainContext* g_main_context_default() { return nullptr; }
gboolean g_main_context_iteration(GMainContext*, gboolean) { return FALSE; }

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
  if (failures == 0) {
    puts("All tests of the bus passed!");
  }
  return failures;
}
