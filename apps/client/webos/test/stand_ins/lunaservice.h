// In place of the library for the bus of a TV, for bus_test.cc: what bus.cc takes of it, by the names of its open version
// (https://github.com/webosose/luna-service2).
#pragma once

struct LSHandle;
struct LSMessage;
struct LSError {
  const char* message;
};
using LSMessageToken = unsigned long;
using LSFilterFunc = bool (*)(LSHandle* handle, LSMessage* message, void* data);
struct GMainContext;

constexpr LSMessageToken LSMESSAGE_TOKEN_INVALID = 0;

bool LSErrorInit(LSError* error);
void LSErrorFree(LSError* error);
bool LSRegister(const char* name, LSHandle** handle, LSError* error);
bool LSGmainContextAttach(LSHandle* handle, GMainContext* context, LSError* error);
bool LSCall(LSHandle* handle, const char* address, const char* question, LSFilterFunc on_answer, void* data,
            LSMessageToken* token, LSError* error);
bool LSCallOneReply(LSHandle* handle, const char* address, const char* question, LSFilterFunc on_answer, void* data,
                    LSMessageToken* token, LSError* error);
bool LSCallCancel(LSHandle* handle, LSMessageToken token, LSError* error);
const char* LSMessageGetPayload(LSMessage* message);
