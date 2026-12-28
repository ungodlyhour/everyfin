// The bus of the TV, on which programs ask its services. This writes down every question and answers with what answers.txt has for
// the address, and with what comes on the pipe /run/luna: "<method> <json>". What a TV with webOS 11.2.0 refused to an app, it refuses
// in those words, and so it does with an address that is not in answers.txt: a TV has no such service. For films there is
// apps/client/test/stand_ins/media_service.cc.
#include <dlfcn.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// From glib, which needs no headers for this.
extern void* g_idle_source_new(void);
extern void g_source_set_callback(void*, int (*)(void*), void*, void*);
extern unsigned g_source_attach(void*, void*);
extern void g_source_unref(void*);
extern void* g_main_loop_get_context(void*);
extern void g_main_context_wakeup(void*);

static const char media_clients[] = "com.webos.media.client.";
static const char media_service[] = "luna://com.webos.media/";

typedef struct {
  void* context;
  char* name;
} LSHandle;

typedef struct {
  int uses;
  unsigned long token;
  char* payload;
} LSMessage;

typedef struct {
  int code;
  char* message;
  const char* file;
  int line;
  const char* function;
  void* padding;
  unsigned long magic;
} LSError;

void LSMessageUnref(LSMessage*);
typedef bool (*Listener)(LSHandle*, LSMessage*, void*);

enum { MOST_CALLS = 1000 };

typedef struct {
  LSHandle* handle;
  Listener listener;  // none, once nobody listens any more
  void* data;
  const char* method;
  bool is_once;
  bool is_refused;
  bool is_of_media;
} Call;
static Call calls[MOST_CALLS];
static unsigned long count;
// The app asks on one thread, and what comes on the pipe is read on another. Both hold this while they look at the calls.
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

typedef struct {
  unsigned long call;
  char* payload;
} Answer;

// Without the addresses in it: they can have the codes in them that let somebody in, and logs are kept and shown to others.
static void write_down(const char* way, const char* name, const char* payload) {
  static const char scheme[] = "://";
  fprintf(stderr, "[bus] %s %s ", way, name);
  for (const char* address; (address = strstr(payload, scheme)); payload = address + strcspn(address, "\"")) {
    fprintf(stderr, "%.*s://...", (int)(address - payload), payload);
  }
  fprintf(stderr, "%s\n", payload);
}

static int deliver(void* data) {
  Answer* answer = data;
  pthread_mutex_lock(&lock);
  const Call call = calls[answer->call];
  // Whoever wants one answer has gone when a second one comes.
  if (call.is_once) {
    calls[answer->call].listener = NULL;
  }
  pthread_mutex_unlock(&lock);
  if (call.listener) {
    LSMessage* message = calloc(1, sizeof *message);
    message->uses = 1;
    message->token = answer->call;
    message->payload = answer->payload;
    write_down("->", call.method, answer->payload);
    call.listener(call.handle, message, call.data);
    LSMessageUnref(message);
  } else {
    free(answer->payload);
  }
  free(answer);
  return 0;
}

// With the lock.
static void answer(unsigned long call, const char* payload) {
  Answer* made = malloc(sizeof *made);
  made->call = call;
  made->payload = strdup(payload);
  calls[call].is_refused = strstr(payload, "\"returnValue\":false");
  void* source = g_idle_source_new();
  g_source_set_callback(source, deliver, made, NULL);
  g_source_attach(source, calls[call].handle->context);
  g_source_unref(source);
  // On a TV it comes in at a connection, which wakes whoever waits for that.
  g_main_context_wakeup(calls[call].handle->context);
}

// With one of these words in it, a question is refused as a whole.
static const struct {
  const char* end;  // of the address
  const char* word;
  const char* reason;
} refusals[] = {
    {"/getConfigs", "tv.model.edidType", "Access denied error"},
    {"/getConfigs", "tv.hw.SoCOutputFrameRate", "Access denied error"},
    {"/getSystemSettings", "\"picture\"", "Access denied"},
    {"/power/getPowerState", "", "Denied method call \\\"getPowerState\\\" for category \\\"/power\\\""},
    {"/getARCState", "", "Denied method call \\\"getARCState\\\" for category \\\"/\\\""},
};

static bool ends_with(const char* address, const char* end) {
  size_t length = strlen(address), rest = strlen(end);
  return length > rest && !strcmp(address + length - rest, end);
}

static bool refuse(unsigned long call, const char* address, const char* payload) {
  const char* refused = getenv("REFUSES");
  if (refused && ends_with(address, refused)) {
    answer(call, "{\"returnValue\":false,\"errorCode\":-1,\"errorText\":\"Denied method call\"}");
    return true;
  }
  for (size_t at = 0; at < sizeof refusals / sizeof *refusals; at++) {
    if (ends_with(address, refusals[at].end) && strstr(payload, refusals[at].word)) {
      char text[512];
      snprintf(text, sizeof text, "{\"returnValue\":false,\"errorCode\":-1,\"errorText\":\"%s\"}", refusals[at].reason);
      answer(call, text);
      return true;
    }
  }
  return false;
}

// What a TV says right away, if anything. Whoever has subscribed hears more of it later, from the pipe. $APP stands for who asks.
static void answer_from_file(unsigned long call, const char* address) {
  static const char scheme[] = "luna://";
  bool is_known = false;
  char line[4096];
  FILE* file = fopen("/run/answers.txt", "r");
  while (file && fgets(line, sizeof line, file)) {
    size_t name_length = strcspn(line, " \n");
    if (strncmp(address, scheme, strlen(scheme)) || strncmp(address + strlen(scheme), line, name_length) ||
        address[strlen(scheme) + name_length]) {
      continue;
    }

    is_known = true;
    char* payload = line + name_length + 1;
    payload[strcspn(payload, "\n")] = 0;
    if (!line[name_length] || !*payload) {
      break;
    }

    char text[sizeof line + 256];
    char* name = strstr(payload, "$APP");
    const char* app = getenv("FLUTTER_APP_ID");
    snprintf(text, sizeof text, "%.*s%s%s", (int)(name ? name - payload : (long)strlen(payload)), payload, name && app ? app : "",
             name ? name + strlen("$APP") : "");
    answer(call, text);
    break;
  }
  if (file) {
    fclose(file);
  }
  if (!is_known) {
    char text[512];
    fprintf(stderr, "[bus] refused: no TV has %s\n", address);
    snprintf(text, sizeof text, "{\"returnValue\":false,\"errorCode\":-1,\"errorText\":\"Service does not exist: %.200s.\"}", address);
    answer(call, text);
  }
}

static void on_media(unsigned long call, char* payload) {
  pthread_mutex_lock(&lock);
  answer(call, payload);
  pthread_mutex_unlock(&lock);
  free(payload);
}

static void* find_media(const char* name) {
  static void* library;
  library = library ? library : dlopen("libmedia_service.so", RTLD_NOW);
  void* found = library ? dlsym(library, name) : NULL;
  if (!found) {
    fprintf(stderr, "[bus] there is no media service: %s\n", dlerror());
    abort();
  }
  return found;
}

static void* read_pipe(void* data) {
  char line[4096];
  for (;;) {
    FILE* pipe = fopen("/run/luna", "r");
    if (!pipe) {
      return NULL;
    }

    while (fgets(line, sizeof line, pipe)) {
      line[strcspn(line, "\n")] = 0;
      char* payload = strchr(line, ' ');
      if (!payload) {
        continue;
      }

      *payload++ = 0;
      bool is_heard = false;
      pthread_mutex_lock(&lock);
      for (unsigned long call = 1; call <= count; call++) {
        if (calls[call].listener && !strcmp(calls[call].method, line) && !calls[call].is_refused) {
          answer(call, payload);
          is_heard = true;
        }
      }
      pthread_mutex_unlock(&lock);
      // An app that has not said that it is there is ended when somebody opens it again, and started anew.
      if (!is_heard && !strcmp(line, "registerNativeApp")) {
        fprintf(stderr, "[bus] the app never said that it is there, so the TV starts it anew\n");
        fclose(fopen("/run/anew", "w"));
        _exit(1);
      }
    }
    fclose(pipe);
  }
}

static bool listen_in(LSHandle* handle, void* context) {
  static pthread_t thread;
  handle->context = context;
  if (!thread) {
    pthread_create(&thread, NULL, read_pipe, NULL);
  }
  return true;
}

bool LSErrorInit(LSError* error) {
  memset(error, 0, sizeof *error);
  return true;
}
void LSErrorFree(LSError* error) {}
bool LSErrorIsSet(LSError* error) { return error && error->code; }
void LSErrorPrint(LSError* error, FILE* file) {}
void LSErrorLogDefault(const char* id, LSError* error) {}

bool LSRegister(const char* name, LSHandle** handle, LSError* error) {
  // An app may have its own ID as a name, with something behind it, or none.
  char folder[4096];
  const char* id = getcwd(folder, sizeof folder) ? strrchr(folder, '/') + 1 : "";
  fprintf(stderr, "[bus] joined as \"%s\"\n", name ? name : "");
  // Whoever installs an app also lets it ask for films, for which every program has such a name (seen from webOS 5.4 to 11.2).
  if (name && strncmp(name, id, strlen(id)) && strncmp(name, media_clients, strlen(media_clients))) {
    error->code = -1;
    error->message = "Invalid permissions for that name";
    return false;
  }

  *handle = calloc(1, sizeof **handle);
  (*handle)->name = strdup(name ? name : "");
  return true;
}
bool LSRegisterApplicationService(const char* name, const char* app, LSHandle** handle, LSError* error) {
  if (!app) {
    return LSRegister(name, handle, error);
  }

  error->code = -1;
  error->message = "Invalid permissions";
  return false;
}
bool LSUnregister(LSHandle* handle, LSError* error) { return true; }
bool LSRegisterCategory(LSHandle* handle, const char* category, void* methods, void* signals, void* properties,
                        LSError* error) {
  return true;
}
bool LSCategorySetData(LSHandle* handle, const char* category, void* data, LSError* error) { return true; }
bool LSGmainAttach(LSHandle* handle, void* loop, LSError* error) {
  return listen_in(handle, g_main_loop_get_context(loop));
}
bool LSGmainContextAttach(LSHandle* handle, void* context, LSError* error) { return listen_in(handle, context); }
void* LSGmainGetContext(LSHandle* handle, LSError* error) { return handle->context; }

// With the lock.
static bool ask(Call asked, const char* address, const char* payload, unsigned long* token) {
  write_down("<-", address, payload);
  if (count + 1 >= MOST_CALLS) {
    return false;
  }

  unsigned long call = ++count;
  asked.method = strdup(strrchr(address, '/') + 1);
  calls[call] = asked;
  if (token) {
    *token = call;
  }

  if (refuse(call, address, payload)) {
    return true;
  }
  if (!strncmp(address, media_service, strlen(media_service))) {
    calls[call].is_of_media = true;
    void (*ask_media)(const char*, const char*, const char*, unsigned long, void (*)(unsigned long, char*)) =
        find_media("media_service_ask");
    ask_media(asked.handle->name, asked.method, payload, call, on_media);
    return true;
  }
  if (!strcmp(calls[call].method, "registerServerStatus")) {
    char text[512];
    const char* name = strstr(payload, "\"serviceName\":\"");
    name = name ? name + strlen("\"serviceName\":\"") : "";
    snprintf(text, sizeof text, "{\"returnValue\":true,\"connected\":true,\"serviceName\":\"%.*s\"}",
             (int)strcspn(name, "\""), name);
    answer(call, text);
  }
  answer_from_file(call, address);
  return true;
}
static bool call(LSHandle* handle, const char* address, const char* payload, Listener listener, void* data, bool is_once,
                 unsigned long* token) {
  pthread_mutex_lock(&lock);
  bool is_asked = ask((Call){.handle = handle, .listener = listener, .data = data, .is_once = is_once}, address, payload, token);
  pthread_mutex_unlock(&lock);
  return is_asked;
}
bool LSCall(LSHandle* handle, const char* address, const char* payload, Listener listener, void* data,
            unsigned long* token, LSError* error) {
  return call(handle, address, payload, listener, data, false, token);
}
bool LSCallOneReply(LSHandle* handle, const char* address, const char* payload, Listener listener, void* data,
                    unsigned long* token, LSError* error) {
  return call(handle, address, payload, listener, data, true, token);
}

// An app has no such rights on a TV (seen on webOS 11.2, which refuses its ID in the function above as well).
static bool may_name(const char* app, LSError* error) {
  if (!app) {
    return true;
  }

  error->code = -1;
  error->message = "LSCallFromApplication but not privileged";
  return false;
}
bool LSCallFromApplication(LSHandle* handle, const char* address, const char* payload, const char* app,
                           Listener listener, void* data, unsigned long* token, LSError* error) {
  return may_name(app, error) && call(handle, address, payload, listener, data, false, token);
}
bool LSCallFromApplicationOneReply(LSHandle* handle, const char* address, const char* payload, const char* app,
                                   Listener listener, void* data, unsigned long* token, LSError* error) {
  return may_name(app, error) && call(handle, address, payload, listener, data, true, token);
}
bool LSCallCancel(LSHandle* handle, unsigned long call, LSError* error) {
  pthread_mutex_lock(&lock);
  if (call < MOST_CALLS) {
    calls[call].listener = NULL;
    // A service only hears of it when somebody follows it no longer.
    if (calls[call].is_of_media && !calls[call].is_once) {
      void (*leave)(const char*) = find_media("media_service_leave");
      leave(handle->name);
    }
  }
  pthread_mutex_unlock(&lock);
  return true;
}
bool LSCallSetTimeout(LSHandle* handle, unsigned long call, int milliseconds, LSError* error) { return true; }
bool LSCallCancelNotificationAdd(LSHandle* handle, void* listener, void* data, LSError* error) { return true; }
bool LSCallCancelNotificationRemove(LSHandle* handle, void* listener, void* data, LSError* error) { return true; }

void LSMessageRef(LSMessage* message) { message->uses++; }
void LSMessageUnref(LSMessage* message) {
  if (--message->uses == 0) {
    free(message->payload);
    free(message);
  }
}
const char* LSMessageGetPayload(LSMessage* message) { return message->payload; }
const char* LSMessageGetKind(LSMessage* message) { return "/"; }
bool LSMessageIsSubscription(LSMessage* message) { return false; }
bool LSMessageIsHubErrorMessage(LSMessage* message) { return false; }
unsigned long LSMessageGetToken(LSMessage* message) { return message->token; }
unsigned long LSMessageGetResponseToken(LSMessage* message) { return message->token; }
bool LSMessageRespond(LSMessage* message, const char* payload, LSError* error) { return true; }

// Only a service needs these, or an app that talks for another. They have to be there for the program to start.
#define NEVER(name) \
  void name(void) { \
    fprintf(stderr, "[bus] " #name " is not pretended\n"); \
    abort(); \
  }
NEVER(LSCallProxyFromApplication)
NEVER(LSCallProxyFromApplicationOneReply)
NEVER(LSMessageAccessPayload)
NEVER(LSMessageGetApplicationID)
NEVER(LSMessageGetCategory)
NEVER(LSMessageGetMethod)
NEVER(LSMessageGetSender)
NEVER(LSMessageGetSenderExePath)
NEVER(LSMessageGetSenderGid)
NEVER(LSMessageGetSenderPid)
NEVER(LSMessageGetSenderProcessInfo)
NEVER(LSMessageGetSenderServiceName)
NEVER(LSMessageGetSenderTrustLevel)
NEVER(LSMessageGetSenderUid)
NEVER(LSMessageGetUniqueToken)
NEVER(LSMessagePrint)
NEVER(LSMessageRespondWithPayload)
NEVER(LSPayloadAttachFd)
NEVER(LSPayloadFree)
NEVER(LSPayloadFromData)
NEVER(LSPayloadFromJson)
NEVER(LSPayloadFromJValue)
NEVER(LSPayloadGetData)
NEVER(LSPayloadGetDataType)
NEVER(LSPayloadGetFd)
NEVER(LSPayloadGetJson)
NEVER(LSPayloadGetJValue)
NEVER(LSSignalCall)
