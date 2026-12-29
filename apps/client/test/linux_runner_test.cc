// Run on a private bus. From apps/client after building for Linux:
// files="test/linux_runner_test.cc linux/runner/window_place.cc linux/runner/sleep_watch.cc"
// c++ -Ilinux/flutter/ephemeral -DAPPLICATION_NAME='"Test"' $files $(pkg-config --cflags --libs gtk+-3.0) -o "$TMPDIR/runner_test"
// "$TMPDIR/runner_test"
#include <fcntl.h>
#include <unistd.h>

#include <string>

#include "../linux/runner/sleep_watch.h"
#include "../linux/runner/window_place.h"

// Neither settings nor a Flutter engine are needed.
std::string data_folder() { g_assert_not_reached(); }

static GAsyncReadyCallback saved;
static gpointer delay;
static bool awake;
static int reader = -1;

void fl_method_channel_invoke_method(FlMethodChannel*, const gchar* name, FlValue*, GCancellable*,
                                     GAsyncReadyCallback callback, gpointer data) {
  if (g_str_equal(name, "sleep")) {
    saved = callback;
    delay = data;
  } else {
    g_assert_cmpstr(name, ==, "wake");
    awake = true;
  }
}

// Stand in for logind. The writing end stays open until the app has told the server.
static void inhibit(GDBusConnection*, const gchar*, const gchar*, const gchar*, const gchar*, GVariant* arguments,
                    GDBusMethodInvocation* call, gpointer) {
  const char *what, *who, *why, *mode;
  g_variant_get(arguments, "(&s&s&s&s)", &what, &who, &why, &mode);
  g_assert_cmpstr(what, ==, "sleep");
  g_assert_cmpstr(mode, ==, "delay");
  int ends[2];
  g_assert_cmpint(pipe2(ends, O_NONBLOCK), ==, 0);
  reader = ends[0];
  auto* fds = g_unix_fd_list_new_from_array(&ends[1], 1);
  g_dbus_method_invocation_return_value_with_unix_fd_list(call, g_variant_new("(h)", 0), fds);
  g_object_unref(fds);
}

static void still_waiting(int fd) {
  char c;
  g_assert_cmpint(read(fd, &c, 1), ==, -1);
  g_assert_cmpint(errno, ==, EAGAIN);
}

static void released(int fd) {
  char c;
  g_assert_cmpint(read(fd, &c, 1), ==, 0);
  close(fd);
}

int main() {
  g_unsetenv("SteamGamepadUI");
  g_setenv("SteamDeck", "1", TRUE);
  g_setenv("XDG_CURRENT_DESKTOP", "KDE", TRUE);
  g_assert_false(in_game_mode());
  g_setenv("SteamGamepadUI", "1", TRUE);
  g_assert_true(in_game_mode());
  g_setenv("SteamGamepadUI", "0", TRUE);
  g_setenv("XDG_CURRENT_DESKTOP", "KDE:gamescope:Wayland", TRUE);
  g_assert_true(in_game_mode());

  alarm(5);
  auto* system = g_test_dbus_new(G_TEST_DBUS_NONE);
  g_test_dbus_up(system);
  g_setenv("DBUS_SYSTEM_BUS_ADDRESS", g_test_dbus_get_bus_address(system), TRUE);
  auto* bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  g_dbus_connection_set_exit_on_close(bus, FALSE);
  auto* info = g_dbus_node_info_new_for_xml(
      "<node><interface name='org.freedesktop.login1.Manager'><method name='Inhibit'>"
      "<arg type='s'/><arg type='s'/><arg type='s'/><arg type='s'/><arg type='h' direction='out'/>"
      "</method></interface></node>",
      nullptr);
  const GDBusInterfaceVTable methods = {inhibit};
  constexpr char path[] = "/org/freedesktop/login1";
  g_dbus_connection_register_object(bus, path, info->interfaces[0], &methods, nullptr, nullptr, nullptr);
  g_bus_own_name_on_connection(bus, "org.freedesktop.login1", G_BUS_NAME_OWNER_FLAGS_NONE, nullptr, nullptr, nullptr,
                               nullptr);

  g_autoptr(GObject) channel = G_OBJECT(g_object_new(G_TYPE_OBJECT, nullptr));
  SleepWatch watch(reinterpret_cast<FlMethodChannel*>(channel));
  auto send = [bus, &path](bool sleeping) {
    g_dbus_connection_emit_signal(bus, nullptr, path, "org.freedesktop.login1.Manager", "PrepareForSleep",
                                  g_variant_new("(b)", sleeping), nullptr);
  };
  auto sleep = [&send]() {
    while (reader < 0) g_main_context_iteration(nullptr, TRUE);
    int fd = reader;
    reader = -1;
    saved = nullptr;
    send(true);
    while (!saved) g_main_context_iteration(nullptr, TRUE);
    still_waiting(fd);
    return fd;
  };
  auto wake = [&send]() {
    awake = false;
    send(false);
    while (!awake) g_main_context_iteration(nullptr, TRUE);
  };

  // No answer ever comes. Waking releases the lock and the next sleep gets its own.
  int first = sleep();
  wake();
  released(first);
  int second = sleep();
  saved(channel, nullptr, delay);
  released(second);
  wake();

  // Run the timeout now. Even an answer during the next sleep belongs to the old one.
  int third = sleep();
  auto late = saved;
  auto previous = delay;
  auto* timeout = g_main_context_find_source_by_user_data(nullptr, &watch);
  g_assert_nonnull(timeout);
  g_source_set_ready_time(timeout, 0);
  while (g_main_context_find_source_by_user_data(nullptr, &watch)) g_main_context_iteration(nullptr, TRUE);
  released(third);
  wake();
  int fourth = sleep();
  late(channel, nullptr, previous);
  still_waiting(fourth);
  saved(channel, nullptr, delay);
  released(fourth);
  g_test_dbus_stop(system);
}
