#include "bus.h"

#include <glib.h>
#include <lunaservice.h>

#include <cstdio>
#include <memory>

namespace {

/// In seconds. A service that is silent for longer has nothing more to say, and the app has given up long before.
constexpr guint kPatience = 60;
constexpr char kSilence[] = R"({"returnValue":false,"errorText":"No answer"})";

struct Question {
  Bus::Listener on_answer;
  Answers wanted;
  LSHandle* handle;
  LSMessageToken token = LSMESSAGE_TOKEN_INVALID;
  /// Runs out when nobody answers, for who wants one answer.
  guint clock = 0;
};

/// All that somebody still wants to hear of. The bus is given nothing but the number: where it does not let go of a
/// question, it may still have an answer to one that is no longer here.
std::map<uintptr_t, std::shared_ptr<Question>> questions;
uintptr_t count = 0;

/// What went wrong, and is forgotten afterwards.
std::string Take(LSError& error) {
  const std::string reason = error.message ? error.message : "no reason";
  LSErrorFree(&error);
  return reason;
}

bool OnAnswer(LSHandle*, LSMessage* message, void* number) {
  const auto found = questions.find(reinterpret_cast<uintptr_t>(number));
  if (found == questions.end()) {
    return true;
  }

  // Whoever hears it may forget it meanwhile.
  const auto question = found->second;
  if (question->wanted != Answers::kAll) {
    questions.erase(found);
  }
  if (question->clock) {
    g_source_remove(question->clock);
  }
  question->on_answer(LSMessageGetPayload(message));
  return true;
}

/// Nobody hears any more of it. Gives what it was.
std::shared_ptr<Question> End(uintptr_t number) {
  const auto question = questions.at(number);
  questions.erase(number);
  LSError error;
  LSErrorInit(&error);
  if (!LSCallCancel(question->handle, question->token, &error)) {
    fprintf(stderr, "The bus of the TV does not let go of a question: %s\n", Take(error).c_str());
  }
  return question;
}

gboolean OnSilence(void* number) {
  End(reinterpret_cast<uintptr_t>(number))->on_answer(kSilence);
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

std::string Bus::Ask(const std::string& address, const std::string& question, Answers wanted, Listener on_answer,
                     int number) {
  if (!handle_) {
    return "The app is not on the bus of the TV";
  }

  const uintptr_t place = ++count;
  auto* data = reinterpret_cast<void*>(place);
  const auto asked = std::make_shared<Question>(Question{std::move(on_answer), wanted, handle_});
  LSError error;
  LSErrorInit(&error);
  const auto ask = wanted == Answers::kAll ? LSCall : LSCallOneReply;
  if (!ask(handle_, address.c_str(), question.c_str(), OnAnswer, data, &asked->token, &error)) {
    return Take(error);
  }

  // Answers come on this thread, so not before it is there.
  questions[place] = asked;
  if (wanted == Answers::kOne) {
    asked->clock = g_timeout_add_seconds(kPatience, OnSilence, data);
  } else if (wanted == Answers::kAll && number) {
    followed_[number] = place;
  }
  return "";
}

void Bus::Forget(int number) {
  const auto found = followed_.find(number);
  if (found == followed_.end()) {
    return;
  }

  End(found->second);
  followed_.erase(found);
}

void Bus::ForgetAll() {
  while (!followed_.empty()) {
    Forget(followed_.begin()->first);
  }
}

void Bus::HandOn() {
  while (g_main_context_iteration(nullptr, FALSE)) {
  }
}
