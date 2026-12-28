// What of the program around the app for LG TVs can be tried without a TV, a window system or a bus.
// tool/test_webos_program.sh compiles it for this computer and runs it. The rest is for tool/test_webos.sh, on a
// pretended TV.
#include <poll.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <unistd.h>

#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <functional>
#include <string>
#include <thread>
#include <vector>

#include "data_folder.h"
#include "ending.h"
#include "flutter/shell/platform/linux_embedded/window/buttons.h"
#include "flutter/shell/platform/linux_embedded/window/languages.h"
#include "flutter/shell/platform/linux_embedded/window/wake.h"

namespace {

using flutter::Buttons;
using Kind = flutter::Buttons::Kind;

int failures = 0;
/// Goes away after the tests.
std::string room;

#define EXPECT(is_so)                                                   \
  if (!(is_so)) {                                                       \
    failures++;                                                         \
    fprintf(stderr, "%s:%d: not so: %s\n", __FILE__, __LINE__, #is_so); \
  }

/// The names in `keyboard_key.g.dart` of Flutter.
constexpr uint64_t kEscape = 0x10000001b, kEnter = 0x10000000d, kChannelUp = 0x100000d0b, kChannelDown = 0x100000d0a,
                   kRed = 0x100000d0c, kGreen = 0x100000d0d, kYellow = 0x100000d0e, kBlue = 0x100000d0f,
                   kPlay = 0x100000d2f, kPause = 0x100000d2e, kStop = 0x100000a07, kRewind = 0x100000d31,
                   kForward = 0x100000d2c, kUp = 0x100000304;

void TestNamesOfButtons() {
  const std::vector<std::pair<uint32_t, uint64_t>> remote = {
      // As Linux has them, and as the remotes of LG do beside that.
      {402, kChannelUp},   {410, kChannelUp},
      {293, kChannelUp},   {403, kChannelDown},
      {411, kChannelDown}, {294, kChannelDown},
      {398, kRed},         {289, kRed},
      {399, kGreen},       {290, kGreen},
      {400, kYellow},      {291, kYellow},
      {401, kBlue},        {292, kBlue},
      {412, kEscape},      {303, kEscape},
      {1, kEscape},        {28, kEnter},
      {353, kEnter},       {103, kUp},
      {207, kPlay},        {119, kPause},
      {128, kStop},        {168, kRewind},
      {208, kForward},     {2, '1'},
      {10, '9'},           {11, '0'},
  };
  for (const auto& [code, name] : remote) {
    Buttons sut;
    const auto down = sut.Hear(code, true, 0, 0);
    EXPECT(down && down->kind == Kind::kDown && down->logical == name && down->code == code);
    EXPECT(down && !down->is_new && down->physical != 0);
    const auto up = sut.Hear(code, false, 0, 0);
    EXPECT(up && up->kind == Kind::kUp && up->logical == name && up->physical == down->physical);
  }
}

void TestCharactersGoFirst() {
  Buttons sut;
  EXPECT(sut.Hear(30, true, 'A', 'A')->logical == 'a');
  EXPECT(sut.Hear(3, true, 'e', 0xe9)->logical == 0xe9);
  // What a keyboard has for Enter is a character as well, which nobody sees.
  EXPECT(sut.Hear(28, true, 0xff0d, '\r')->logical == kEnter);
}

void TestHeldButtons() {
  Buttons sut;
  EXPECT(!sut.Hear(103, false, 0, 0));
  EXPECT(sut.Hear(103, true, 0, 0)->kind == Kind::kDown);
  EXPECT(sut.Hear(103, true, 0, 0)->kind == Kind::kRepeat);
  EXPECT(sut.Hear(108, true, 0, 0)->kind == Kind::kDown);

  const auto gone = sut.LetGo();
  EXPECT(gone.size() == 2 && gone[0].kind == Kind::kUp && gone[0].code == 103 && gone[0].logical == kUp);
  EXPECT(sut.LetGo().empty());
  EXPECT(!sut.Hear(103, false, 0, 0));
  EXPECT(sut.Hear(103, true, 0, 0)->kind == Kind::kDown);
}

void TestUnknownButtonsAreNewOnce() {
  Buttons sut;
  const auto first = sut.Hear(614, true, 0, 0);
  EXPECT(first->is_new && first->logical != 0);
  EXPECT(!sut.Hear(614, true, 0, 0)->is_new);
  sut.Hear(614, false, 0, 0);
  EXPECT(!sut.Hear(614, true, 0, 0)->is_new);
  EXPECT(sut.Hear(615, true, 0, 0)->is_new);
}

void TestTheArrowIsNoButton() {
  Buttons sut;
  // By its number, and by its symbol where another webOS has other numbers.
  for (const auto& [code, symbol] : {std::pair{1198, 0}, {1199, 0}, {700, 0x01200201}, {700, 0x01200202}}) {
    EXPECT(!sut.Hear(code, true, symbol, 0));
    EXPECT(!sut.Hear(code, false, symbol, 0));
  }
  sut.Hear(1198, true, 0, 0);
  EXPECT(sut.LetGo().empty());
}

void TestLanguages() {
  const auto is = [](const char* name, const char* language, const char* script, const char* country) {
    const auto read = flutter::ReadLanguage(name);
    return read.language == language && read.script == script && read.country == country;
  };
  EXPECT(is("de-DE", "de", "", "DE"));
  EXPECT(is("en", "en", "", ""));
  EXPECT(is("zh-Hant-TW", "zh", "Hant", "TW"));
  EXPECT(is("sr-Latn-RS", "sr", "Latn", "RS"));
  EXPECT(is("es-419", "es", "", "419"));
  EXPECT(is("", "", "", ""));
}

void TestWake() {
  auto& sut = flutter::Wake::Get();
  pollfd file = {sut.file(), POLLIN, 0};
  EXPECT(poll(&file, 1, 0) == 0);
  std::thread([&sut] {
    sut.Ring();
    sut.Ring();
  }).join();
  EXPECT(poll(&file, 1, 0) == 1);
  sut.Clear();
  EXPECT(poll(&file, 1, 0) == 0);
  // Nothing to clear is no reason to wait.
  sut.Clear();
}

void TestTheTvEndsTheApp() {
  auto& wake = flutter::Wake::Get();
  pollfd file = {wake.file(), POLLIN, 0};
  FollowEnd();
  EXPECT(!IsToldToEnd());
  EXPECT(poll(&file, 1, 0) == 0);
  raise(SIGTERM);
  EXPECT(IsToldToEnd());
  EXPECT(poll(&file, 1, 0) == 1);
  wake.Clear();
  // The next one is for an app that hangs.
  struct sigaction next = {};
  EXPECT(sigaction(SIGTERM, nullptr, &next) == 0);
  EXPECT(next.sa_handler == SIG_DFL);
}

/// A folder of its own for a test, with nothing in it.
std::string MakeHome() {
  std::string home = room + "/home.XXXXXX";
  EXPECT(mkdtemp(home.data()) != nullptr);
  return home;
}

void Write(const std::string& file) { std::ofstream(file) << "x"; }

void TestDataStaysWhereItIs() {
  const std::string home = MakeHome(), first = home + "/app/appdata/.data", second = home + "/second";
  // As after an update: what was there is found, wherever another place would be.
  mkdir(second.c_str(), S_IRWXU);
  Write(second + "/settings.json");
  EXPECT(FindDataFolder({first, second}) == second);

  mkdir((home + "/app").c_str(), S_IRWXU);
  mkdir((home + "/app/appdata").c_str(), S_IRWXU);
  mkdir(first.c_str(), S_IRWXU);
  // Pictures, and settings that nobody has finished writing, say nothing about who is signed in.
  mkdir((first + "/pictures").c_str(), S_IRWXU);
  Write(first + "/settings.json.new");
  EXPECT(FindDataFolder({first, second}) == second);

  Write(first + "/settings.json");
  EXPECT(FindDataFolder({first, second}) == first);
  EXPECT(FindDataFolder({second, first}) == second);
}

void TestDataIsFoundOnAFullTv() {
  const std::string home = MakeHome(), first = home + "/first", second = home + "/second";
  mkdir(first.c_str(), S_IRWXU);
  Write(first + "/settings.json");

  // From here on a file can be made and nothing be written into it, also by root.
  rlimit before;
  getrlimit(RLIMIT_FSIZE, &before);
  const rlimit full = {0, before.rlim_max};
  std::signal(SIGXFSZ, SIG_IGN);
  setrlimit(RLIMIT_FSIZE, &full);
  const std::string found = FindDataFolder({second, first});
  setrlimit(RLIMIT_FSIZE, &before);
  EXPECT(found == first);
}

void TestSettingsOfSomebodyElseAreNotOurs() {
  const std::string home = MakeHome(), locked = home + "/locked", open = home + "/open";
  mkdir(locked.c_str(), S_IRWXU);
  Write(locked + "/settings.json");
  chmod(locked.c_str(), 0);
  // Nothing is closed to root.
  EXPECT(FindDataFolder({locked, open}) == (geteuid() == 0 ? locked : open));
  chmod(locked.c_str(), S_IRWXU);
}

void TestDataGetsTheFirstPlaceThatTakesIt() {
  const std::string home = MakeHome(), locked = home + "/file/data", open = home + "/open/deep/data";
  // Nobody can make a folder in a file, not even root.
  Write(home + "/file");
  EXPECT(FindDataFolder({locked, open, home + "/later"}) == open);
  struct stat made;
  EXPECT(stat(open.c_str(), &made) == 0 && (made.st_mode & 0777) == S_IRWXU);
  EXPECT(stat((home + "/later").c_str(), &made) != 0);
  EXPECT(FindDataFolder({locked}) == locked);
}

void TestPlacesOfAnInstalledCopy() {
  const auto places = GetDataPlaces("/media/developer/apps/usr/palm/applications/org.everyfin", "org.everyfin");
  // The one that every version had until now.
  EXPECT(places.front() == "/media/developer/apps/usr/palm/applications/org.everyfin/appdata/.data");
  for (const auto& place : places) {
    EXPECT(place == places.front() || place.find("org.everyfin") != std::string::npos);
  }
}

}  // namespace

int main(int, char** arguments) {
  room = arguments[1];
  TestNamesOfButtons();
  TestCharactersGoFirst();
  TestHeldButtons();
  TestUnknownButtonsAreNewOnce();
  TestTheArrowIsNoButton();
  TestLanguages();
  TestWake();
  TestTheTvEndsTheApp();
  TestDataStaysWhereItIs();
  TestDataIsFoundOnAFullTv();
  TestSettingsOfSomebodyElseAreNotOurs();
  TestDataGetsTheFirstPlaceThatTakesIt();
  TestPlacesOfAnInstalledCopy();
  if (failures == 0) {
    puts("All tests passed!");
  }
  return failures;
}
