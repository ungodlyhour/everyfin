#ifndef RUNNER_SLEEP_WATCH_H_
#define RUNNER_SLEEP_WATCH_H_

#include <flutter_linux/flutter_linux.h>

// Listens to logind for the lifetime of the app.
class SleepWatch {
 public:
  explicit SleepWatch(FlMethodChannel* channel);

 private:
  static void OnBus(GObject*, GAsyncResult* result, gpointer self);
  static void OnDelay(GObject* bus, GAsyncResult* result, gpointer self);
  static void OnSleep(GDBusConnection*, const gchar*, const gchar*, const gchar*, const gchar*, GVariant* parameters,
                      gpointer self);
  static void OnSaved(GObject* channel, GAsyncResult*, gpointer cycle);
  void AskForTime();
  void Release();

  FlMethodChannel* channel_;
  GDBusConnection* bus_ = nullptr;
  GUnixFDList* delay_ = nullptr;
  guint timeout_ = 0;
  gsize cycle_ = 0;
  bool sleeping_ = false;
};

#endif  // RUNNER_SLEEP_WATCH_H_
