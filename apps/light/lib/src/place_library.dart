part of 'pages.dart';

/// The tabs above the contents of a library or Live TV.
class _Sections {
  _Sections(this.page, List<String> labels, this.index, this.change, {required this.focused}) {
    final line = add(page.root, 'sub-bar');
    buttons = [for (final label in labels) add(line, 'button', label)];
    buttons[index].classList.add('current');
    if (focused) page.select(buttons[index]);
    page.enterContent = () {
      if (focused) press(Key.ok);
    };
  }

  final Page page;
  late final List<web.HTMLElement> buttons;
  final int index;
  late int at = index;
  final void Function(int index, bool preview) change;
  late Action enter;
  bool focused;
  Timer? _pause;

  void dispose() => _pause?.cancel();

  void focus() {
    focused = true;
    at = index;
    page.select(buttons[at]);
  }

  void press(Key key) {
    _pause?.cancel();
    switch (key) {
      case Key.up:
        page.upToMusic();
      case Key.back:
        page.back();
      case Key.ok || Key.down:
        if (at != index) return change(at, false);
        focused = false;
        enter();
      case Key.left || Key.right:
        at = (at + (key == Key.left ? -1 : 1)).clamp(0, buttons.length - 1);
        page.select(buttons[at]);
        if (at != index) _pause = Timer(delay('backdropDelay'), () => page.whenInFront(() => change(at, true)));
    }
  }
}

/// A page that covers [source], and also the song that plays over that. It stays when the song is over.
Page _above(Page source, String name) => _overlay(source, '$name covering', on: source.app.screen);

/// Opens what lay over [source] once more, over that.
Action _resumeOver(Page source, void Function(Page page) open) => () {
  source.app._show(source, source.resume);
  open(source.app.current!);
};

extension Layers on App {
  /// Nothing lies over [page] any more.
  void _uncover(Page page) {
    current = page;
    page.uncover();
    page.backdrop?.wake();
    if (music case final strip? when !strip.page.root.isConnected) strip.attach(page);
    // Somebody may have chosen what comes over the page next, or still wait for an answer. Whatever would make the page
    // anew waits for that as well.
    web.window.requestAnimationFrame(
      ((num _) => current == page && !(music?.selected ?? false) ? page.goOn() : null).toJS,
    );
  }
}

/// A page over [source], which has neither keys nor the highlight until this is gone. What covers the song that plays is in
/// front of that as well.
Page _overlay(Page source, String name, {Action? onClose, web.Element? on}) {
  final app = source.app;
  final strip = app.music;
  final song = source.isA('covering') && source != strip?.page ? null : strip?._playing?.root;
  final root = add(on ?? song ?? source.root, name);
  source.cover();
  final overlay = app.current = Page(app, root, () {
    onClose?.call();
    root.remove();
    app._uncover(source);
    if (source.isA('live-tv')) source.onShow?.call();
  });
  overlay.resume = () => source.resume();
  overlay.backdrop = source.backdrop;
  overlay.source = source;
  overlay.controlBelow = source.controlBelow;
  overlay.onHide = () => source.onHide?.call();
  overlay.onShow = () => source.onShow?.call();
  overlay.leave = () {
    source.bar?.dispose();
    source.leave();
  };
  return overlay;
}
