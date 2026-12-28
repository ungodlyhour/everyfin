#include "bus.h"

#include <glib.h>
#include <lunaservice.h>

#include <cstdio>
#include <cstdlib>
#include <memory>

namespace {

/// A service that is silent for longer has nothing more to say. The app itself has given up long before.
constexpr guint kPatience = 10;
constexpr char kSilence[] = R"({"returnValue":false,"errorText":"No answer"})";

struct Question {
  Bus::Listener on_answer;
  bool is_followed;
  LSHandle* handle = nullptr;
  LSMessageToken token = LSMESSAGE_TOKEN_INVALID;
  /// Runs out when nobody answers. There is none for a question whose answers are followed.
  guint clock = 0;
};

/// What went wrong, and is forgotten afterwards.
std::string Take(LSError& error) {
  const std::string reason = error.message ? error.message : "no reason";
  LSErrorFree(&error);
  return reason;
}

bool OnAnswer(LSHandle*, LSMessage* message, void* data) {
  auto* question = static_cast<Question*>(data);
  question->on_answer(LSMessageGetPayload(message));
  if (!question->is_followed) {
    g_source_remove(question->clock);
    delete question;
  }
  return true;
}

gboolean OnSilence(void* data) {
  auto* question = static_cast<Question*>(data);
  LSError error;
  LSErrorInit(&error);
  if (!LSCallCancel(question->handle, question->token, &error)) {
    LSErrorFree(&error);
  }
  question->on_answer(kSilence);
  delete question;
  return G_SOURCE_REMOVE;
}

}  // namespace

void Bus::Join(const std::string& app_id) {
  // An app may use its ID as its name, or the one that the open webOS hands to each program. Without a name it can
  // still ask.
  for (const char* name :
       {app_id.c_str(), static_cast<const char*>(getenv("LS2_NAME")), static_cast<const char*>("")}) {
    if (!name) {
      continue;
    }

    LSError error;
    LSErrorInit(&error);
    // Its name says which app it is. The TV refuses an app that gives its ID besides, here and with each question.
    if (!LSRegister(*name ? name : nullptr, &handle_, &error)) {
      fprintf(stderr, "The TV does not let \"%s\" onto its bus: %s\n", name, Take(error).c_str());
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

std::string Bus::Ask(const std::string& address, const std::string& question, bool is_followed, Listener on_answer) {
  if (!handle_) {
    return "The app is not on the bus of the TV";
  }

  auto asked = std::make_unique<Question>(Question{std::move(on_answer), is_followed, handle_});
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
  }
  asked.release();
  return "";
}

void Bus::HandOn() {
  while (g_main_context_iteration(nullptr, FALSE)) {
  }
}
