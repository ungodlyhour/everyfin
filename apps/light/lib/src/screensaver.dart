part of 'pages.dart';

/// A page change or key releases the picture, including any still decoding.
class _Saver {
  _Saver(this.app) {
    idle.isIdle.listen((asleep) {
      if (asleep) {
        _show();
      } else {
        _timer?.cancel();
        _image?.removeAttribute('src');
        _image = null;
        _root?.remove();
        _root = null;
        // What came meanwhile. Another page can be about to open.
        scheduleMicrotask(() => app.current?.goOn());
      }
    });
  }
  final App app;
  DevicePreferences get device => app.platform.device;
  late final idle = IdleWatch(limit: () => device.screensaverDelay, steady: () => app.platform.clock.steady);
  Timer? _timer;
  web.HTMLImageElement? _image;
  web.HTMLElement? _root;
  bool touch() => idle.touch();
  void rest() => idle.rest();

  void _show() {
    final session = app.session;
    if (session == null ||
        session.isMoving ||
        session.hasVideo ||
        app.music?.visible == true ||
        session.account.id != app.accounts.active.value?.id ||
        session.hidden) {
      idle.touch();
      return;
    }
    final root = _root = add(app.screen, 'saver');
    final content = add(root, 'saver-content')..style.opacity = '${device.screensaverBrightness.value / 100}';
    void clock() {
      var place = 0;
      final time = add(content, 'type-display moving');
      void move() {
        time.className = 'type-display moving place-${place++ % 4}';
        time.textContent = formatTime(app.platform.clock.now());
      }

      move();
      _timer = Timer.periodic(const Duration(seconds: 30), (_) => move());
    }

    switch (device.screensaver.value) {
      case ScreensaverKind.pictures:
        final show = PictureShow(client: session.client, isForAllAges: device.isScreensaverForAllAges.value);
        Future<void> next() async {
          try {
            final item = await show.next();
            if (root != _root) return;
            final art = item?.backdrop ?? item?.wide;
            if (art == null) return clock();
            final picture = web.HTMLImageElement()..className = 'art';
            _image = picture;
            picture.src = art
                .uriWithin(session.client, width: pixels(widthOf('canvas')), height: pixels(heightOf('canvas')))
                .toString();
            await picture.decode().toDart;
            if (root != _root) return;
            content.textContent = '';
            content.appendChild(picture);
            _timer = Timer(Duration(seconds: device.screensaverSeconds.value), next);
          } on Object {
            if (root == _root) clock();
          }
        }
        unawaited(next());
      case ScreensaverKind.clock:
        clock();
      case ScreensaverKind.black || ScreensaverKind.off:
        break;
    }
  }
}
