// In place of glib, for bus_test.cc: what bus.cc takes of it, with a clock that a test sets.
#pragma once

using guint = unsigned int;
using gboolean = int;
using GSourceFunc = gboolean (*)(void*);
struct GMainContext;

constexpr gboolean FALSE = 0;
constexpr gboolean G_SOURCE_REMOVE = 0;

guint g_timeout_add_seconds(guint seconds, GSourceFunc act, void* data);
gboolean g_source_remove(guint number);
GMainContext* g_main_context_default();
gboolean g_main_context_iteration(GMainContext* context, gboolean may_block);
