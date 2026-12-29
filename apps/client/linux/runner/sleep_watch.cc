#include "sleep_watch.h"

namespace {

constexpr char kService[] = "org.freedesktop.login1";
constexpr char kPath[] = "/org/freedesktop/login1";
constexpr char kManager[] = "org.freedesktop.login1.Manager";

constexpr char kWatch[] = "sleep-watch";
constexpr guint kWaitMs = 3000;

}  // namespace

SleepWatch::SleepWatch(FlMethodChannel* channel) : channel_(channel) {
  g_object_set_data(G_OBJECT(channel), kWatch, this);
  g_bus_get(G_BUS_TYPE_SYSTEM, nullptr, OnBus, this);
}

void SleepWatch::OnBus(GObject*, GAsyncResult* result, gpointer self) {
  SleepWatch* watch = static_cast<SleepWatch*>(self);
  watch->bus_ = g_bus_get_finish(result, nullptr);
  if (!watch->bus_) {
    return;
  }
  g_dbus_connection_set_exit_on_close(watch->bus_, FALSE);
  g_dbus_connection_signal_subscribe(watch->bus_, kService, kManager, "PrepareForSleep", kPath, nullptr,
                                     G_DBUS_SIGNAL_FLAGS_NONE, OnSleep, watch, nullptr);
  watch->AskForTime();
}

// Without this logind may already have put the computer to sleep by the time the signal arrives.
void SleepWatch::AskForTime() {
  g_dbus_connection_call_with_unix_fd_list(
      bus_, kService, kPath, kManager, "Inhibit",
      g_variant_new("(ssss)", "sleep", APPLICATION_NAME, "Save playback position", "delay"), G_VARIANT_TYPE("(h)"),
      G_DBUS_CALL_FLAGS_NONE, -1, nullptr, nullptr, OnDelay, this);
}

void SleepWatch::OnDelay(GObject* bus, GAsyncResult* result, gpointer self) {
  SleepWatch* watch = static_cast<SleepWatch*>(self);
  GUnixFDList* delay = nullptr;
  g_autoptr(GVariant) answer =
      g_dbus_connection_call_with_unix_fd_list_finish(G_DBUS_CONNECTION(bus), &delay, result, nullptr);
  if (answer && !watch->sleeping_) {
    g_set_object(&watch->delay_, delay);
  }
  g_clear_object(&delay);
}

// The reply can come after waking, even while waiting for the next one.
void SleepWatch::OnSaved(GObject* channel, GAsyncResult*, gpointer cycle) {
  auto* watch = static_cast<SleepWatch*>(g_object_get_data(channel, kWatch));
  if (watch->sleeping_ && watch->cycle_ == GPOINTER_TO_SIZE(cycle)) {
    watch->Release();
  }
}

void SleepWatch::Release() {
  g_clear_handle_id(&timeout_, g_source_remove);
  g_clear_object(&delay_);
}

void SleepWatch::OnSleep(GDBusConnection*, const gchar*, const gchar*, const gchar*, const gchar*, GVariant* parameters,
                         gpointer self) {
  if (!g_variant_is_of_type(parameters, G_VARIANT_TYPE("(b)"))) {
    return;
  }
  SleepWatch* watch = static_cast<SleepWatch*>(self);
  gboolean sleeping;
  g_variant_get(parameters, "(b)", &sleeping);
  if (watch->sleeping_ == sleeping) {
    return;
  }
  watch->sleeping_ = sleeping;
  if (sleeping) {
    watch->cycle_++;
    if (watch->delay_) {
      watch->timeout_ = g_timeout_add(
          kWaitMs,
          [](gpointer self) {
            static_cast<SleepWatch*>(self)->Release();
            return G_SOURCE_REMOVE;
          },
          watch);
    }
    fl_method_channel_invoke_method(watch->channel_, "sleep", nullptr, nullptr, OnSaved,
                                    GSIZE_TO_POINTER(watch->cycle_));
  } else {
    watch->Release();
    watch->AskForTime();
    fl_method_channel_invoke_method(watch->channel_, "wake", nullptr, nullptr, nullptr, nullptr);
  }
}
