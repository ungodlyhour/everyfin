#include "flutter/shell/platform/linux_embedded/window/buttons.h"

#include <algorithm>
#include <iterator>
#include <map>
#include <unordered_map>

namespace flutter {
namespace {

/// Where Flutter puts what only one system knows, here that of Linux.
constexpr uint64_t kOfLinux = 0x1500000000;
constexpr uint32_t kSpace = 0x20;
constexpr uint32_t kDelete = 0x7f;

/// The TV tells of its arrow as if it was a button: once when it comes, and once when it goes. The symbols are the same
/// on every webOS (`qweboskeyextension.h` in the open one, Apache-2.0). The numbers were seen on webOS 11.2.
constexpr uint32_t kArrowSymbols[] = {0x01200201, 0x01200202};
constexpr uint32_t kArrowCodes[] = {1198, 1199};

/// What a button stands for, unless the TV has a character for it (`keyboard_key.g.dart` in Flutter, BSD-3-Clause, The
/// Flutter Authors). The remotes of LG have numbers of their own from 289 to 303, besides those of Linux from 398 on:
/// 293 and 294 were measured on a Magic Remote, and so were the colours
/// (https://github.com/plyn-tv/plyn/blob/main/docs/remote-keys.md).
const std::unordered_map<uint32_t, uint64_t> kMeanings = {
    {1, 0x10000001b},    // escape
    {2, 0x31},           // 1
    {3, 0x32},           // 2
    {4, 0x33},           // 3
    {5, 0x34},           // 4
    {6, 0x35},           // 5
    {7, 0x36},           // 6
    {8, 0x37},           // 7
    {9, 0x38},           // 8
    {10, 0x39},          // 9
    {11, 0x30},          // 0
    {14, 0x100000008},   // backspace
    {15, 0x100000009},   // tab
    {28, 0x10000000d},   // enter
    {29, 0x200000100},   // controlLeft
    {42, 0x200000102},   // shiftLeft
    {54, 0x200000103},   // shiftRight
    {56, 0x200000104},   // altLeft
    {96, 0x20000020d},   // numpadEnter
    {97, 0x200000101},   // controlRight
    {100, 0x200000105},  // altRight
    {102, 0x100000306},  // home
    {103, 0x100000304},  // arrowUp
    {104, 0x100000308},  // pageUp
    {105, 0x100000302},  // arrowLeft
    {106, 0x100000303},  // arrowRight
    {107, 0x100000305},  // end
    {108, 0x100000301},  // arrowDown
    {109, 0x100000307},  // pageDown
    {110, 0x100000407},  // insert
    {111, 0x10000007f},  // delete
    {113, 0x100000a11},  // audioVolumeMute
    {114, 0x100000a0f},  // audioVolumeDown
    {115, 0x100000a10},  // audioVolumeUp
    {119, 0x100000d2e},  // mediaPause
    {125, 0x200000106},  // metaLeft
    {126, 0x200000107},  // metaRight
    {128, 0x100000a07},  // mediaStop
    {163, 0x100000a08},  // mediaTrackNext
    {164, 0x100000a05},  // mediaPlayPause
    {165, 0x100000a09},  // mediaTrackPrevious
    {166, 0x100000a07},  // mediaStop
    {168, 0x100000d31},  // mediaRewind
    {174, 0x100000d15},  // exit
    {201, 0x100000d2e},  // mediaPause
    {207, 0x100000d2f},  // mediaPlay
    {208, 0x100000d2c},  // mediaFastForward
    {289, 0x100000d0c},  // colorF0Red
    {290, 0x100000d0d},  // colorF1Green
    {291, 0x100000d0e},  // colorF2Yellow
    {292, 0x100000d0f},  // colorF3Blue
    {293, 0x100000d0b},  // channelUp
    {294, 0x100000d0a},  // channelDown
    {303, 0x10000001b},  // escape
    {352, 0x10000000d},  // enter
    {353, 0x10000000d},  // enter
    {358, 0x100000d25},  // info
    {362, 0x100000d22},  // guide
    {398, 0x100000d0c},  // colorF0Red
    {399, 0x100000d0d},  // colorF1Green
    {400, 0x100000d0e},  // colorF2Yellow
    {401, 0x100000d0f},  // colorF3Blue
    {402, 0x100000d0b},  // channelUp
    {403, 0x100000d0a},  // channelDown
    {410, 0x100000d0b},  // channelUp
    {411, 0x100000d0a},  // channelDown
    {412, 0x10000001b},  // escape
};

/// Where a button is on a keyboard (`kLinuxToPhysicalKey` in `keyboard_maps.g.dart` in Flutter, BSD-3-Clause, The
/// Flutter Authors).
const std::unordered_map<uint32_t, uint64_t> kPlaces = {
    {1, 0x70029},   {2, 0x7001e},   {3, 0x7001f},   {4, 0x70020},   {5, 0x70021},   {6, 0x70022},   {7, 0x70023},
    {8, 0x70024},   {9, 0x70025},   {10, 0x70026},  {11, 0x70027},  {12, 0x7002d},  {13, 0x7002e},  {14, 0x7002a},
    {15, 0x7002b},  {16, 0x70014},  {17, 0x7001a},  {18, 0x70008},  {19, 0x70015},  {20, 0x70017},  {21, 0x7001c},
    {22, 0x70018},  {23, 0x7000c},  {24, 0x70012},  {25, 0x70013},  {26, 0x7002f},  {27, 0x70030},  {28, 0x70028},
    {29, 0x700e0},  {30, 0x70004},  {31, 0x70016},  {32, 0x70007},  {33, 0x70009},  {34, 0x7000a},  {35, 0x7000b},
    {36, 0x7000d},  {37, 0x7000e},  {38, 0x7000f},  {39, 0x70033},  {40, 0x70034},  {41, 0x70035},  {42, 0x700e1},
    {43, 0x70031},  {44, 0x7001d},  {45, 0x7001b},  {46, 0x70006},  {47, 0x70019},  {48, 0x70005},  {49, 0x70011},
    {50, 0x70010},  {51, 0x70036},  {52, 0x70037},  {53, 0x70038},  {54, 0x700e5},  {55, 0x70055},  {56, 0x700e2},
    {57, 0x7002c},  {58, 0x70039},  {59, 0x7003a},  {60, 0x7003b},  {61, 0x7003c},  {62, 0x7003d},  {63, 0x7003e},
    {64, 0x7003f},  {65, 0x70040},  {66, 0x70041},  {67, 0x70042},  {68, 0x70043},  {69, 0x70053},  {70, 0x70047},
    {71, 0x7005f},  {72, 0x70060},  {73, 0x70061},  {74, 0x70056},  {75, 0x7005c},  {76, 0x7005d},  {77, 0x7005e},
    {78, 0x70057},  {79, 0x70059},  {80, 0x7005a},  {81, 0x7005b},  {82, 0x70062},  {83, 0x70063},  {85, 0x70094},
    {86, 0x70064},  {87, 0x70044},  {88, 0x70045},  {89, 0x70087},  {90, 0x70092},  {91, 0x70093},  {92, 0x7008a},
    {93, 0x70088},  {94, 0x7008b},  {96, 0x70058},  {97, 0x700e4},  {98, 0x70054},  {99, 0x70046},  {100, 0x700e6},
    {102, 0x7004a}, {103, 0x70052}, {104, 0x7004b}, {105, 0x70050}, {106, 0x7004f}, {107, 0x7004d}, {108, 0x70051},
    {109, 0x7004e}, {110, 0x70049}, {111, 0x7004c}, {113, 0x7007f}, {114, 0x70081}, {115, 0x70080}, {116, 0x70066},
    {117, 0x70067}, {118, 0x700d7}, {119, 0x70048}, {120, 0xc029f}, {121, 0x70085}, {122, 0x70090}, {123, 0x70091},
    {124, 0x70089}, {125, 0x700e3}, {126, 0x700e7}, {127, 0x70065}, {128, 0xc0226}, {129, 0x70079}, {131, 0x7007a},
    {132, 0x70077}, {133, 0x7007c}, {134, 0x70074}, {135, 0x7007d}, {136, 0x7007e}, {137, 0x7007b}, {138, 0x70075},
    {140, 0xc0192}, {142, 0x10082}, {143, 0x10083}, {144, 0xc0194}, {150, 0xc0196}, {152, 0xc019e}, {155, 0xc018a},
    {156, 0xc022a}, {158, 0xc0224}, {159, 0xc0225}, {161, 0xc00b8}, {163, 0xc00b5}, {164, 0xc00cd}, {165, 0xc00b6},
    {166, 0xc00b7}, {167, 0xc00b2}, {168, 0xc00b4}, {169, 0xc008c}, {171, 0xc0183}, {172, 0xc0223}, {173, 0xc0227},
    {174, 0xc0094}, {179, 0x700b6}, {180, 0x700b7}, {181, 0xc0201}, {182, 0xc0279}, {183, 0x70068}, {184, 0x70069},
    {185, 0x7006a}, {186, 0x7006b}, {187, 0x7006c}, {188, 0x7006d}, {189, 0x7006e}, {190, 0x7006f}, {191, 0x70070},
    {192, 0x70071}, {193, 0x70072}, {194, 0x70073}, {201, 0xc00b1}, {206, 0xc0203}, {207, 0xc00b0}, {208, 0xc00b3},
    {209, 0xc00e5}, {210, 0xc0208}, {217, 0xc0221}, {224, 0xc0070}, {225, 0xc006f}, {227, 0x100b5}, {229, 0xc007a},
    {230, 0xc0079}, {231, 0xc028c}, {232, 0xc0289}, {233, 0xc028b}, {234, 0xc0207}, {235, 0xc01a7}, {244, 0xc0075},
    {248, 0x18},    {358, 0xc0060}, {362, 0xc008d}, {370, 0xc0061}, {372, 0xc0232}, {374, 0xc01ae}, {392, 0xc01b7},
    {397, 0xc018e}, {402, 0xc009c}, {403, 0xc009d}, {405, 0xc0083}, {410, 0xc009c}, {411, 0xc009d}, {418, 0xc022d},
    {419, 0xc022e}, {421, 0xc0184}, {423, 0xc0186}, {429, 0xc018d}, {431, 0xc0072}, {432, 0xc01ab}, {433, 0xc019c},
    {579, 0xc019f}, {580, 0xc01a2}, {581, 0xc01b1}, {582, 0xc00cf}, {583, 0xc01cb}, {584, 0xc029d}, {592, 0xc0073},
    {593, 0xc0074}, {633, 0x17},
};

template <typename Map>
uint64_t Find(const Map& map, uint32_t code) {
  const auto found = map.find(code);
  return found == map.end() ? 0 : found->second;
}

bool IsArrow(uint32_t code, uint32_t symbol) {
  return std::count(std::begin(kArrowSymbols), std::end(kArrowSymbols), symbol) ||
         std::count(std::begin(kArrowCodes), std::end(kArrowCodes), code);
}

uint64_t GetMeaning(uint32_t code, uint32_t symbol, uint32_t character) {
  if (character >= kSpace && character != kDelete) {
    return character >= 'A' && character <= 'Z' ? character - 'A' + 'a' : character;
  }

  const uint64_t meaning = Find(kMeanings, code);
  return meaning ? meaning : kOfLinux + (symbol ? symbol : code);
}

}  // namespace

std::optional<Buttons::Press> Buttons::Hear(uint32_t code, bool is_down, uint32_t symbol, uint32_t character) {
  if (IsArrow(code, symbol)) {
    return std::nullopt;
  }

  const auto held = held_.find(code);
  if (held != held_.end()) {
    const Names names = held->second;
    if (!is_down) {
      held_.erase(held);
    }
    return Press{is_down ? Kind::kRepeat : Kind::kUp, code, names.logical, names.physical, false};
  }
  if (!is_down) {
    return std::nullopt;
  }

  const uint64_t place = Find(kPlaces, code);
  const Names names = {GetMeaning(code, symbol, character), place ? place : kOfLinux + code};
  held_[code] = names;
  const bool is_known = place || character || Find(kMeanings, code);
  return Press{Kind::kDown, code, names.logical, names.physical, !is_known && unknown_.insert(code).second};
}

std::vector<Buttons::Press> Buttons::LetGo() {
  std::vector<Press> gone;
  for (const auto& [code, names] : held_) {
    gone.push_back({Kind::kUp, code, names.logical, names.physical, false});
  }
  held_.clear();
  return gone;
}

}  // namespace flutter
