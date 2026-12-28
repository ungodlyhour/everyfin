#include "bus.h"

#include <glib.h>
#include <lunaservice.h>

#include <cstdio>
#include <memory>

struct BusQuestion {
  Bus::Listener on_answer;
  bool is_followed;
  LSHandle* handle = nullptr;
  LSMessageToken token = LSMESSAGE_TOKEN_INVALID;
  /// Runs out when nobody answers. There is none for a question whose answers are followed.
  guint clock = 0;
};

namespace {

/// In seconds. A service that is silent for longer has nothing more to say. The app itself has given up long before,
/// but still wants to hear of a film that comes late.
constexpr guint kPatience = 60;
constexpr char kSilence[] = R"({"returnValue":false,"errorText":"No answer"})";

/// What went wrong, and is forgotten afterwards.
std::string Take(LSError& error) {
  const std::string reason = error.message ? error.message : "no reason";
  LSErrorFree(&error);
  return reason;
}

bool OnAnswer(LSHandle*, LSMessage* message, void* data) {
  auto* question = static_cast<BusQuestion*>(data);
  question->on_answer(LSMessageGetPayload(message));
  if (!question->is_followed) {
    g_source_remove(question->clock);
    delete question;
  }
  return true;
}

void Cancel(const BusQuestion& question) {
  LSError error;
  LSErrorInit(&error);
  if (!LSCallCancel(question.handle, question.token, &error)) {
    LSErrorFree(&error);
  }
}

gboolean OnSilence(void* data) {
  auto* question = static_cast<BusQuestion*>(data);
  Cancel(*question);
  question->on_answer(kSilence);
  delete question;
  return G_SOURCE_REMOVE;
}

}  // namespace

void Bus::Join(const std::vector<std::string>& names) {
  for (const auto& name : names) {
    LSError error;
    LSErrorInit(&error);
    // Its name says which app it is. The TV refuses an app that gives its ID besides, here and with each question.
    if (!LSRegister(name.empty() ? nullptr : name.c_str(), &handle_, &error)) {
      fprintf(stderr, "The TV does not let \"%s\" onto its bus: %s\n", name.c_str(), Take(error).c_str());
      handle_ = nullptr;
      continue;
    }
    if (LSGmainContextAttach(handle_, g_main_context_default(), &error)) {
      return;
    }

    fprintf(stderr, "Nothing can be heard on the bus of the TV: %s\n", Take(error).c_str());
    handle_ = nullptr;
  }
}

std::string Bus::Ask(const std::string& address, const std::string& question, bool is_followed, Listener on_answer,
                     int number) {
  if (!handle_) {
    return "The app is not on the bus of the TV";
  }

  auto asked = std::make_unique<BusQuestion>(BusQuestion{std::move(on_answer), is_followed, handle_});
  LSError error;
  LSErrorInit(&error);
  const auto ask = is_followed ? LSCall : LSCallOneReply;
  if (!ask(handle_, address.c_str(), question.c_str(), OnAnswer, asked.get(), &asked->token, &error)) {
    return Take(error);
  }

  // It lives until the answer, or for as long as the app does. Both come on this thread, so not before the clock is
  // there.
  if (!is_followed) {
    asked->clock = g_timeout_add_seconds(kPatience, OnSilence, asked.get());
  } else if (number) {
    followed_[number] = asked.get();
  }
  asked.release();
  return "";
}

bool Bus::Forget(int number) {
  const auto found = followed_.find(number);
  if (found == followed_.end()) {
    return false;
  }

  Cancel(*found->second);
  delete found->second;
  followed_.erase(found);
  return true;
}

void Bus::HandOn() {
  while (g_main_context_iteration(nullptr, FALSE)) {
  }
}
