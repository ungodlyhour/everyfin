#pragma once

#include <wayland-client.h>

#include <functional>
#include <map>
#include <string>

struct wl_webos_shell;
struct wl_webos_shell_surface;
struct wl_webos_foreign;
struct wl_webos_exported;

namespace flutter {

/// What a TV with webOS wants beyond Wayland, after the protocols of the open webOS
/// (https://github.com/webosose/webos-wayland-extensions, Apache-2.0).
class WebosWindow {
 public:
  /// There is one window for the whole program.
  static WebosWindow& Get();

  /// Takes what the window needs of what the TV offers. False for what others may take as well.
  bool Take(wl_registry* registry, uint32_t name, const char* interface, uint32_t version);
  bool is_offered() const { return shell_ && webos_shell_; }

  void Open(wl_display* display, wl_compositor* compositor, wl_surface* surface, const char* app_id);
  /// Somebody opens the app again that runs already. The TV leaves it to the app to show itself.
  void ComeToFront();
  /// Null until the window is open.
  wl_display* display() const { return display_; }

  /// The TV draws the arrow where its remote points, unless the app wants none.
  void ShowArrow(bool is_shown);
  /// The remote points at the app now, and the TV wants to hear about the arrow anew.
  void OnPointer(wl_pointer* pointer, uint32_t serial);
  void OnPointerGone(wl_pointer* pointer);
  /// Whatever is held down now, the app will not hear of its end: somebody else gets the buttons.
  void OnButtonsGone();

  /// A window behind the app that a film can be shown in. Its name, or nothing when the TV makes none.
  std::string OpenFilmWindow();
  /// Shows that part of the film there, both as left, top, width and height.
  void PlaceFilmWindow(const std::string& name, const int part[4], const int place[4]);
  void CloseFilmWindow(const std::string& name);

  /// Nothing is held down any more.
  std::function<void()> on_buttons_gone;
  /// Another app is in front, or this one is again.
  std::function<void(bool is_seen)> on_seen;
  /// Somebody wants the app to end: the TV, or the app itself.
  std::function<void()> on_close;

 private:
  void SendArrow();
  /// A picture with nothing to see in it. Null when there is no memory to share.
  wl_buffer* MakeEmptyPicture();

  wl_shell* shell_ = nullptr;
  wl_webos_shell* webos_shell_ = nullptr;
  wl_webos_foreign* foreign_ = nullptr;
  wl_shm* memory_ = nullptr;
  wl_display* display_ = nullptr;
  wl_compositor* compositor_ = nullptr;
  wl_surface* surface_ = nullptr;
  wl_webos_shell_surface* webos_surface_ = nullptr;

  bool has_arrow_ = true;
  wl_pointer* pointer_ = nullptr;
  uint32_t pointer_serial_ = 0;
  wl_surface* arrow_ = nullptr;
  wl_buffer* empty_ = nullptr;

  std::map<std::string, wl_webos_exported*> film_windows_;
};

}  // namespace flutter
