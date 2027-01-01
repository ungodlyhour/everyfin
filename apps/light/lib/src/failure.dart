part of 'pages.dart';

typedef _Step = ({String label, String? icon, Action choose});

/// How long to wait before something that failed with [error] is asked for once more. Null to leave that to whoever reads
/// what is wrong.
typedef _Again = Duration? Function(Object error);

Duration? _onceThere(Object error) => error is ServerUnreachable ? retryDelay : null;

/// Why a page could not be loaded, with buttons beside each other for what helps: ErrorPanel in the client.
class _Failure {
  _Failure(App app, Action back, this._describe, List<_Step> steps) : page = app.open('failure', back) {
    _cornerOnWay(page);
    final panel = add(page.root, 'panel');
    add(panel, 'glyph error');
    _words = add(panel, 'heading');
    final line = add(panel, 'answers');
    final buttons = [
      for (final (:label, :icon, choose: _) in steps)
        (icon == null ? add(line, 'button') : add(add(line, 'button'), 'glyph $icon').parentElement! as web.HTMLElement)
          ..appendChild(web.Text(label)),
    ];
    var at = 0;
    page
      ..select(buttons.first)
      ..press = (key) {
        switch (key) {
          case Key.back:
            page.back();
          case Key.ok:
            steps[at].choose();
          case Key.up:
            page.upToMusic();
          case Key.left || Key.right:
            at = (at + (key == Key.left ? -1 : 1)).clamp(0, buttons.length - 1);
            page.select(buttons[at]);
          case Key.down:
            break;
        }
      };
  }

  final Page page;
  final String Function(Object error) _describe;
  late final web.HTMLElement _words;

  /// Another attempt has failed as well. The highlight stays on the same button.
  void say(Object error) => _write(_words, _describe(error));

  /// Asks again by itself as long as [every] says so, and shows the answer once nothing is over the page.
  void follow<T>(Object error, _Again every, Future<T> Function() ask, void Function(T) show) {
    say(error);
    final app = page.app;
    page.leave = _askAgain(
      page,
      error,
      every,
      ask,
      say: say,
      // Whatever is over the page keeps it as it is. The next answer comes soon.
      isFree: () => app.current == page && app.music?.selected != true,
      show: (answer) => app._show(page, () => show(answer)),
    );
  }
}

/// Goes on asking for what failed with [error] as long as [every] says so and somebody sees [page], until what this
/// returns is called. An answer counts when the place for it [isFree].
Action _askAgain<T>(
  Page page,
  Object error,
  _Again every,
  Future<T> Function() ask, {
  required void Function(Object error) say,
  required bool Function() isFree,
  required void Function(T answer) show,
}) {
  if (every(error) == null) return () {};
  var last = error;
  var isAsking = false;
  Future<void> again() async {
    if (isAsking || every(last) == null) return;
    isAsking = true;
    try {
      final answer = await ask();
      if (isFree()) show(answer);
    } on Exception catch (error) {
      say(last = error);
    } finally {
      isAsking = false;
    }
  }

  return _WhileSeen(page, every: () => every(last) ?? retryDelay, onTurn: () => unawaited(again())).stop;
}

extension Failures on App {
  /// Puts another page in the place of [page], unless that goes on itself. Whoever is on the places above it, on the face or on the song stays there.
  void _show(Page page, Action show) {
    if (page.bar case final bar?) bar.places.preview = bar.focused;
    final (wasOnFace, wasOnSong) = (page.corner.isSelected, music?.selected == true);
    show();
    if (current == page) return;
    if (wasOnFace) current!.corner.enter();
    if (wasOnSong && !music!.selected) music!.select();
  }

  /// What was written down for whoever runs the server, sent from [page].
  Future<void> _report(Page page) async {
    final sent = await _hold(page, () async => (file: await session!.report()));
    if (sent == null || !page.active) return;
    final file = sent.file;
    _inform(
      page,
      file == null ? t('report_refused') : t('report_sent'),
      detail: file == null ? t('report_refused_detail') : t('report_sent_detail', {'file': file}),
    );
  }
}
