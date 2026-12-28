// Stands in for the library by which a TV with webOS 4 shares out the plane that films lie on (libAcbAPI). It takes what an app says of a
// film, and says a moment later that it is done, on a thread of its own as the real one does. There is a picture once it has heard, in this
// order, whose film it is, that this is there, what the picture is made of, where to show it, and that it plays. What comes before the last
// word is done with is lost, as others saw it on their TVs: then there is sound without a picture.
//
// An app with the ID "refused" gets no plane. What was asked can be read with `stand_in_said`. On the pretended TV it stands in the log, and
// /run/tv hears when a picture comes and goes.
#include <pthread.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

enum { PLANE = 7, BUSY_MICROSECONDS = 100000, IN_FRONT = 1, THERE = 1, PLAYING = 2, PAUSED = 3 };
enum { KNOWS_FILM = 1, KNOWS_STATE = 2, KNOWS_PICTURE = 4, KNOWS_PLACE = 8, KNOWS_ALL = 15 };

typedef void (*Hear)(long plane, long task, long event, long app, long film, const char* reply);

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static Hear hear;
static char said[1 << 16];
static int known, app_state, film_state;
static bool has_picture;
static long tasks, done;

static void note(const char* what, const char* detail) {
  const size_t used = strlen(said);
  snprintf(said + used, sizeof said - used, "%s%s\n", what, detail);
  fprintf(stderr, "[plane] %s%s\n", what, detail);
}

static void look(void) {
  const bool shows = known == KNOWS_ALL && app_state == IN_FRONT && (film_state == PLAYING || film_state == PAUSED);
  if (shows == has_picture) {
    return;
  }

  has_picture = shows;
  note(shows ? "there is a picture" : "the plane is black", "");
  FILE* tv = access("/run/tv", W_OK) == 0 ? fopen("/run/tv", "w") : NULL;
  if (tv) {
    fprintf(tv, "plane %d\n", shows);
    fclose(tv);
  }
}

static void* finish(void* data) {
  const long task = (long)data;
  usleep(BUSY_MICROSECONDS);
  pthread_mutex_lock(&lock);
  done = task > done ? task : done;
  const int app = app_state, film = film_state;
  look();
  pthread_mutex_unlock(&lock);
  if (hear) {
    hear(PLANE, task, 1, app, film, "{\"returnValue\":true}");
  }
  return NULL;
}

// What comes too early is only noted, and has a task all the same. Before the film has a name there is nothing to do at all.
static int begin(int fact, int needed, long* task) {
  if (!(known & KNOWS_FILM)) {
    return 0;
  }
  // Where to show it, and whether it plays, others said in one breath.
  const bool is_idle = done == tasks || (known & KNOWS_PICTURE);
  if (is_idle && (known & needed) == needed) {
    known |= fact;
  } else {
    note("too early", "");
  }
  *task = ++tasks;
  pthread_t thread;
  pthread_create(&thread, NULL, finish, (void*)*task);
  pthread_detach(thread);
  return 1;
}

long AcbAPI_create(void) { return PLANE; }

bool AcbAPI_initialize(long plane, int kind, const char* app, Hear listener) {
  char text[128];
  snprintf(text, sizeof text, "%s, kind %d", app, kind);
  note("opened by ", text);
  hear = listener;
  if (strcmp(app, "refused")) {
    return true;
  }

  // It may have something to say all the same.
  pthread_t thread;
  pthread_create(&thread, NULL, finish, (void*)0);
  pthread_detach(thread);
  return false;
}

bool AcbAPI_setSinkType(long plane, int screen) { return screen == 0; }

bool AcbAPI_setMediaId(long plane, const char* film) {
  pthread_mutex_lock(&lock);
  note("film ", film);
  known = KNOWS_FILM;
  film_state = 0;
  look();
  pthread_mutex_unlock(&lock);
  return true;
}

int AcbAPI_setState(long plane, int app, int film, long* task) {
  char text[32];
  snprintf(text, sizeof text, "%d %d", app, film);
  pthread_mutex_lock(&lock);
  note("state ", text);
  app_state = app;
  film_state = film;
  const int answer = begin(KNOWS_STATE, KNOWS_FILM, task);
  if (film == 0) {
    known = 0;
  }
  pthread_mutex_unlock(&lock);
  return answer;
}

int AcbAPI_setMediaVideoData(long plane, const char* picture, long* task) {
  pthread_mutex_lock(&lock);
  note("picture ", picture);
  const int answer = begin(KNOWS_PICTURE, KNOWS_FILM | KNOWS_STATE, task);
  pthread_mutex_unlock(&lock);
  return answer;
}

int AcbAPI_setDisplayWindow(long plane, long left, long top, long width, long height, bool is_whole, long* task) {
  char text[96];
  snprintf(text, sizeof text, "%ld,%ld %ldx%ld%s", left, top, width, height, is_whole ? ", the whole screen" : "");
  pthread_mutex_lock(&lock);
  note("place ", text);
  const int answer = begin(KNOWS_PLACE, KNOWS_FILM | KNOWS_STATE | KNOWS_PICTURE, task);
  pthread_mutex_unlock(&lock);
  return answer;
}

int AcbAPI_finalize(long plane) {
  note("given back", "");
  return 1;
}

const char* stand_in_said(void) { return said; }
