part of 'pages.dart';

/// A question in the middle, over what somebody was doing there: askQuestion in the client. The remote starts on the
/// first answer. Back is none of them.
void _ask(Page page, String title, {String? detail, required List<(String, Action)> answers, String style = ''}) {
  final asking = _overlay(page, 'asking $style');
  final panel = add(asking.root, 'question');
  add(panel, 'question-title type-title', title);
  if (detail != null) add(panel, 'question-detail type-body', detail);
  final line = add(panel, 'question-answers');
  final buttons = [for (final (name, _) in answers) add(line, 'button', name)];
  var at = 0;
  asking.select(buttons.first);
  asking.press = (key) {
    if (key == Key.back) return asking.back();
    if (key == Key.ok) {
      asking.back();
      return answers[at].$2();
    }
    if (key != Key.left && key != Key.right) return;
    at = (at + (key == Key.left ? -1 : 1)).clamp(0, buttons.length - 1);
    asking.select(buttons[at]);
  };
}

/// A question about requests, which goes away with them.
void _askAbout<T>(Page page, Question<T> question, void Function(T) onAnswer) => _ask(
  page,
  question.title,
  detail: question.detail,
  answers: [for (final (label, value) in question.answers) (label, () => onAnswer(value))],
  style: 'of-requests',
);

extension on Page {
  /// All keys go to what is in front of the page, also those that are held or turn a list. Returns what gives them back.
  Action lend(void Function(Key) taker) {
    final before = (press: press, repeat: repeat, hold: hold, onChannel: onChannel, control: control);
    press = taker;
    repeat = hold = onChannel = control = null;
    return () {
      press = before.press;
      repeat = before.repeat;
      hold = before.hold;
      onChannel = before.onChannel;
      control = before.control;
    };
  }
}

/// Holds [page] until the server has answered, so that nothing is asked for twice. Back ends the wait and not the act,
/// whose message still comes. Null if it did not work or nobody waited for it.
Future<T?> _hold<T extends Object>(
  Page page,
  Future<T> Function() act, {
  String? done,
  String Function(Exception) describe = problem,
}) {
  final app = page.app;
  final session = app.session;
  final answer = Completer<T?>();
  T? found;
  final over = _overlay(page, 'held', onClose: () => answer.complete(found));
  waiting(over.root);
  void say(String text) {
    // It is none of the business of whoever came next.
    if (session == app.session) app.toasts.show(text);
  }

  Future<void> attempt() async {
    try {
      found = await act();
      if (done != null) say(done);
    } on Exception catch (error) {
      say(describe(error));
    }
    if (over.active) return over.back();
    // Somebody did not wait, or another page has opened.
    if (!answer.isCompleted) answer.complete(null);
  }

  unawaited(attempt());
  return answer.future;
}

/// The same for what has no answer. Returns whether it worked and somebody waited for it.
Future<bool> _attempt(Page page, Future<void> Function() act, {String? done}) async =>
    await _hold(page, () async {
      await act();
      return true;
    }, done: done) ??
    false;

/// Something to choose at the side of a page, which then has the keys back.
class _Drawer extends _Options {
  _Drawer(super.page, [super.style = 'library-options']);

  late Action _giveBack;
  bool _isOver = false;

  /// The [chosen] ones have a tick.
  void ask(String title, List<_Option> options, {Set<int> chosen = const {}, int focus = 0}) {
    _giveBack = page.lend(press);
    fill(title, options, chosen: chosen, focus: focus);
  }

  void fill(String title, List<_Option> options, {Set<int> chosen = const {}, int focus = 0}) => show(
    title,
    [
      for (final (index, option) in options.indexed)
        (name: option.name, on: chosen.contains(index), choose: () => choose(option)),
    ],
    look: (index) => options[index],
    focus: focus,
  );

  void choose(_Option option) {
    closed();
    option.choose();
  }

  @override
  void closed() {
    if (_isOver) return;
    _isOver = true;
    _giveBack();
    page.whenBrowsing?.call();
  }
}

/// Several can have a tick, so it stays until somebody goes back.
class _Ticks extends _Drawer {
  _Ticks(super.page);

  @override
  void press(Key key) => key == Key.ok ? choices[at].choose() : super.press(key);

  @override
  void choose(_Option option) => option.choose();
}
