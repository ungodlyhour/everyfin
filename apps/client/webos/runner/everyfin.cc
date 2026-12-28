// The program around the app on an LG TV: Flutter's engine, Sony's window code and this, and nothing of LG's.
#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <limits.h>
#include <unistd.h>

#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <iterator>
#include <string>

#include "bus.h"
#include "channels.h"
#include "data_folder.h"
#include "development_log.h"
#include "ending.h"
#include "films.h"
#include "flutter/shell/platform/linux_embedded/window/webos_window.h"
#include "plane.h"
#include "rapidjson/document.h"
#include "rapidjson/pointer.h"
#include "start.h"
#include "waiting.h"

namespace {

/// Where the program lies. An app is installed in a folder with its ID for a name.
std::string FindFolder() {
  char program[PATH_MAX] = {};
  const ssize_t length = readlink("/proc/self/exe", program, sizeof(program) - 1);
  const std::string path(program, length > 0 ? length : 0);
  return path.substr(0, path.rfind('/'));
}

/// What Dart and Flutter look for in their surroundings. No other thread runs yet that could look at the same time.
void SetSurroundings(const std::string& folder, const std::string& id, const Start& start) {
  const std::string data = FindDataFolder(GetDataPlaces(folder, id));
  fprintf(stderr, "The data is in %s\n", data.c_str());
  setenv("HOME", data.c_str(), 1);
  setenv("FLUTTER_APPDATA_HOME", data.c_str(), 1);
  setenv("FLUTTER_APP_ID", id.c_str(), 1);
  if (start.has_window_log) {
    // The library for Wayland looks for this.
    setenv("WAYLAND_DEBUG", "1", 1);
  }
  setenv("FLUTTER_ENGINE_SWITCHES", std::to_string(start.switches.size()).c_str(), 1);
  for (size_t at = 0; at < start.switches.size(); at++) {
    setenv(("FLUTTER_ENGINE_SWITCH_" + std::to_string(at + 1)).c_str(), start.switches[at].c_str(), 1);
  }
}

std::string GetText(const rapidjson::Document& json, const char* where) {
  const auto* text = json.HasParseError() ? nullptr : rapidjson::Pointer(where).Get(json);
  return text && text->IsString() ? text->GetString() : "";
}

/// Who knows which apps there are, by the names that it has had. LG's open browser for the TVs of 2018 and 2019 asks the
/// second.
constexpr const char* kAppManagers[] = {"com.webos.service.applicationmanager", "com.webos.applicationManager"};

/// Tells the TV that the app is there. Otherwise it would end the app and start it anew when somebody opens it again.
void Register(Bus& bus, Channels& channels, size_t manager = 0) {
  const auto ask_next = [&bus, &channels, manager] {
    if (manager + 1 < std::size(kAppManagers)) {
      Register(bus, channels, manager + 1);
    }
  };
  const auto hear = [&channels, ask_next](const char* answer) {
    rapidjson::Document said;
    said.Parse(answer);
    // To an app that registers in this way webOS 11.2 says "message", and the open webOS says "event".
    const std::string event = GetText(said, said.HasParseError() || !said.IsObject() || !said.HasMember("event") ? "/message" : "/event");
    const std::string error = GetText(said, "/errorText");
    // Nothing else of it: an address that the app is to open can have the codes in it that let somebody in.
    fprintf(stderr, "The TV says of the app: %s\n",
            !event.empty()   ? event.c_str()
            : !error.empty() ? error.c_str()
                             : "neither an event nor an error");
    if (event == "relaunch") {
      flutter::WebosWindow::Get().ComeToFront();
      channels.OnStart(answer);
    } else if (event == "close") {
      flutter::WebosWindow::Get().on_close();
    } else if (event.empty() && !error.empty()) {
      ask_next();
    }
  };
  const std::string refusal = bus.Ask(std::string("luna://") + kAppManagers[manager] + "/registerNativeApp",
                                      R"({"subscribe":true})", true, hear);
  if (!refusal.empty()) {
    fprintf(stderr, "The TV does not hear that the app is there: %s\n", refusal.c_str());
    ask_next();
  }
}

/// Now, and whenever somebody chooses another one.
void FollowLanguage(Bus& bus, flutter::FlutterEngine& engine) {
  bus.Ask("luna://com.webos.settingsservice/getSystemSettings", R"({"keys":["localeInfo"],"subscribe":true})", true,
          [&engine, last = std::string()](const char* answer) mutable {
            rapidjson::Document said;
            said.Parse(answer);
            const std::string language = GetText(said, "/settings/localeInfo/locales/UI");
            if (language.empty()) {
              fprintf(stderr, "The TV does not say its language: %s\n", answer);
            } else if (language != last) {
              fprintf(stderr, "The language of the TV is %s\n", language.c_str());
              engine.SetLanguage(last = language);
            }
          });
}

}  // namespace

int main(int count, char** arguments) {
  StartDevelopmentLog();
  // Writing to somebody who has hung up is an error for whoever writes, and no reason to end the app.
  std::signal(SIGPIPE, SIG_IGN);
  FollowEnd();

  const std::string folder = FindFolder();
  const std::string id = folder.substr(folder.rfind('/') + 1);
  const Start start = ReadStart(folder, count > 1 ? arguments[1] : nullptr);
  SetSurroundings(folder, id, start);

  flutter::FlutterViewController::ViewProperties view = {};
  view.width = start.width;
  view.height = start.height;
  view.view_mode = flutter::FlutterViewController::ViewMode::kNormal;
  view.title = "Everyfin";
  view.app_id = id;
  view.text_scale_factor = 1;
  view.scale_factor = 1;
  view.force_scale_factor = true;
  view.enable_vsync = true;
  view.use_mouse_cursor = true;
  // Out here, so that the answers are on their way while the engine starts.
  Bus bus;
  // An app may use its ID as its name, or the one that the open webOS hands to each program. Without a name it can
  // still ask.
  const char* given = getenv("LS2_NAME");
  bus.Join({id, given ? given : "", ""});
  flutter::FlutterViewController controller(view, flutter::DartProject(std::wstring(folder.begin(), folder.end())));
  auto* display = flutter::WebosWindow::Get().display();
  if (!controller.engine() || !controller.view() || !display) {
    fprintf(stderr, "The app got no window\n");
    return EXIT_FAILURE;
  }

  Channels channels(controller.engine()->messenger(), bus);
  Register(bus, channels);
  FollowLanguage(bus, *controller.engine());
  while (!IsToldToEnd() && controller.view()->DispatchEvent()) {
    bus.HandOn();
    WaitForWork(display, controller.engine()->ProcessMessages());
  }
  // Before the window goes away: a TV may freeze when a film outlives the window that shows it.
  EndFilms();
  channels.EndFilms();
  EndPlane();
  return EXIT_SUCCESS;
}
