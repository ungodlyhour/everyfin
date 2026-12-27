#include "start.h"

#include <algorithm>
#include <cstdio>
#include <fstream>
#include <iterator>
#include <sstream>

#include "rapidjson/document.h"

namespace {

using Json = rapidjson::Value;

/// Any app on the TV can start this one, so only these few that harm nobody.
constexpr const char* kKnownSwitches[] = {"enable-impeller", "old-gen-heap-size"};

const Json* Find(const Json& json, const char* name) {
  if (!json.IsObject()) {
    return nullptr;
  }

  const auto found = json.FindMember(name);
  return found == json.MemberEnd() ? nullptr : &found->value;
}

std::string Describe(const Json& value) {
  if (value.IsBool()) {
    return value.GetBool() ? "true" : "false";
  }
  return value.IsInt() ? std::to_string(value.GetInt()) : value.IsString() ? value.GetString() : "";
}

void ReadSwitches(const Json* json, std::vector<std::string>& into) {
  if (!json || !json->IsObject()) {
    return;
  }

  for (const auto& [name, value] : json->GetObject()) {
    const std::string one = name.GetString();
    if (std::find(std::begin(kKnownSwitches), std::end(kKnownSwitches), one) == std::end(kKnownSwitches)) {
      fprintf(stderr, "Nobody may set %s from outside\n", one.c_str());
      continue;
    }

    into.push_back(one + "=" + Describe(value));
    fprintf(stderr, "Started with %s\n", into.back().c_str());
  }
}

}  // namespace

Start ReadStart(const std::string& folder, const char* said) {
  Start start = {1920, 1080, {}, false};
  std::ifstream file(folder + "/appinfo.json");
  std::stringstream text;
  text << file.rdbuf();
  rapidjson::Document info;
  info.Parse(text.str().c_str());
  if (const Json* size = info.HasParseError() ? nullptr : Find(info, "resolution"); size && size->IsString()) {
    sscanf(size->GetString(), "%dx%d", &start.width, &start.height);
  }

  rapidjson::Document parameters;
  parameters.Parse(said ? said : "{}");
  if (parameters.HasParseError()) {
    return start;
  }

  // Some TVs hand them over as they are, and others among more of their own.
  for (const Json* said_by : {static_cast<const Json*>(&parameters), Find(parameters, "parameters")}) {
    if (said_by) {
      ReadSwitches(Find(*said_by, "switches"), start.switches);
      const Json* log = Find(*said_by, "windowLog");
      start.has_window_log |= log && log->IsBool() && log->GetBool();
    }
  }
  return start;
}
