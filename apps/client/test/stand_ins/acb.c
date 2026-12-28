// Stands in for the library by which a TV with webOS 4 shares out the plane that films lie on (libAcbAPI). It takes what an app says of a
// film, and says a moment later that it is done, on a thread of its own as the real one does. There is a picture once it has heard, in this
// order, whose film it is, that this is there, what the picture is made of, where to show it, and that it plays. What comes before the last
// word is done with is lost, as others saw it on their TVs: then there is sound without a picture. After it was given back it still says
// something to whoever had it, as nobody has promised that a real one does not.
//
// An app with the ID "refused" gets no plane, and "refused slowly" hears that only after a while. What was asked can be read with
// `stand_in_said`. On the pretended TV it stands in the log, and /run/tv hears when a picture comes and goes.
#include <pthread.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

enum { PLANE = 7, DONE = 1, IN_FRONT = 1, THERE = 1, PLAYING = 2, PAUSED = 3 };
enum { BUSY_MICROSECONDS = 100000, SLOW_NANOSECONDS = 500000000 };
enum { KNOWS_FILM = 1, KNOWS_STATE = 2, KNOWS_PICTURE = 4, KNOWS_PLACE = 8, KNOWS_ALL = 15 };

typedef void (*Hear)(long plane, long task, long event, long app, long film, const char* reply);

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static Hear hear;
static char said[1 << 16];
static int known, app_state, film_state;
static bool has_picture;
static char owner[128];
static const char yes[] = "{\"returnValue\":true}";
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

// For whoever listened when it was asked for, and not for whoever has the plane by then.
typedef struct {
  Hear hear;
  long task;
  long event;
  char reply[128];
} Word;

static void* finish(void* data) {
  Word* word = data;
  usleep(BUSY_MICROSECONDS);
  pthread_mutex_lock(&lock);
  done = word->task > done ? word->task : done;
  const int app = app_state, film = film_state;
  look();
  pthread_mutex_unlock(&lock);
  word->hear(PLANE, word->task, word->event, app, film, word->reply);
  free(word);
  return NULL;
}

static void say_later(long task, long event, const char* reply) {
  Word* word = malloc(sizeof *word);
  *word = (Word){.hear = hear, .task = task, .event = event};
  snprintf(word->reply, sizeof word->reply, "%s", reply);
  pthread_t thread;
  pthread_create(&thread, NULL, finish, word);
  pthread_detach(thread);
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
  say_later(*task, DONE, yes);
  return 1;
}

long AcbAPI_create(void) { return PLANE; }

bool AcbAPI_initialize(long plane, int kind, const char* app, Hear listener) {
  char text[128];
  snprintf(owner, sizeof owner, "%s", app);
  snprintf(text, sizeof text, "%s, kind %d", app, kind);
  note("opened by ", text);
  hear = listener;
  if (strncmp(app, "refused", strlen("refused"))) {
    return true;
  }
  if (strstr(app, "slowly")) {
    // The signals of Dart cut every other sleep short.
    struct timespec rest = {.tv_nsec = SLOW_NANOSECONDS};
    while (nanosleep(&rest, &rest)) {
    }
  }

  // It may have something to say all the same.
  say_later(0, DONE, yes);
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
  // On the pretended TV this is there for as long as a film, see ndl_media.cc.
  if (access("/run/film.there", F_OK) == 0) {
    note("the TV freezes: a film is there without its plane", "");
  }
  say_later(0, 0, owner);
  return 1;
}

const char* stand_in_said(void) { return said; }
