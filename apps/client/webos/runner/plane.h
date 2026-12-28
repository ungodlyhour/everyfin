#pragma once

#include <cstdint>

#include "films.h"

// The plane that a TV with webOS 4 shows a film on, one of 2018 or 2019, for `film_plane.dart`. Those TVs have no windows
// for films. They share out one plane behind all apps, and a library of theirs passes on whose film it is to show.

extern "C" {

/// Hears what the TV says of the task with that number. After it has done one, `event` was 1 on every TV that somebody has
/// looked at. The `reply` is a copy that whoever hears it has to free.
using PlaneTell = void (*)(int64_t task, int64_t event, char* reply);

/// Asks for the plane in the name of that app: 0 for a yes, or one of `PlaneRefusal`. Once is enough for as long as the
/// program runs.
EVERYFIN_ASKED_BY_NAME int64_t everyfin_plane_open(const char* app_id, PlaneTell tell);

/// The film that the media service has under that name is the one to show from now on. 0 for a yes.
EVERYFIN_ASKED_BY_NAME int64_t everyfin_plane_take(const char* film);

/// Each of these begins a task, and says its number. What `app` and `film` stand for is in the order of `PlaneState` in
/// Dart.
EVERYFIN_ASKED_BY_NAME int64_t everyfin_plane_state(int32_t is_seen, int32_t film);
/// What the picture is made of, as JSON.
EVERYFIN_ASKED_BY_NAME int64_t everyfin_plane_describe(const char* picture);
/// Shows it on the whole screen.
EVERYFIN_ASKED_BY_NAME int64_t everyfin_plane_fill();
}

/// The TV has no such library, as from webOS 5 on, or it says no.
enum PlaneRefusal : int64_t { kNoPlane = -2, kPlaneRefused = -1 };

/// After the films and before the window: gives the plane back.
void EndPlane();
