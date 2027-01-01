part of 'pages.dart';

/// A question in the middle, over what somebody was doing there: askQuestion in the client. The remote starts on the
/// first answer. Back is none of them, and leads on to [onBack].
void _ask(
  Page page,
  String title, {
  String? detail,
  required List<(String, Action)> answers,
  Action? onBack,
  String style = '',
}) {
  final asking = _overlay(page, 'asking $style');
  final panel = add(asking.root, 'question');
  add(panel, 'question-title type-title', title);
  if (detail != null) add(panel, 'question-detail type-body', detail);
  final line = add(panel, 'question-answers');
  final buttons = [for (final (name, _) in answers) add(line, 'button', name)];
  var at = 0;
  asking.select(buttons.first);
  asking.press = (key) {
    if (key == Key.back) {
      asking.back();
      return onBack?.call();
    }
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

/// Says something that is worth reading before going on.
void _inform(Page page, String title, {String? detail}) =>
    _ask(page, title, detail: detail, answers: [(t('ok'), () {})]);

/// Holds [page] until the server has answered, so that nothing is asked for twice. Back ends the wait and not the act,
/// whose message still comes. Null if it did not work or nobody waited for it. A [text] is for what can take long.
Future<T?> _hold<T extends Object>(
  Page page,
  Future<T> Function() act, {
  String? text,
  String? done,
  String Function(Exception) describe = _explain,
}) {
  final app = page.app;
  final session = app.session;
  final answer = Completer<T?>();
  T? found;
  final over = _overlay(page, 'held', onClose: () => answer.complete(found));
  waiting(over.root);
  if (text != null) add(over.root, 'looking type-heading', text);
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
Future<bool> _attempt(
  Page page,
  Future<void> Function() act, {
  String? done,
  String Function(Exception) describe = _explain,
}) async =>
    await _hold(
      page,
      () async {
        await act();
        return true;
      },
      done: done,
      describe: describe,
    ) ??
    false;

/// The same for what makes [page] another one. It is made anew however long that took, unless somebody has gone on.
Future<void> _alter(Page page, Future<void> Function() act, Action renew, {String? done}) async {
  var isWaitedFor = true;
  void finish() => page.whenFree(() => page.app._show(page, renew));

  final hasWorked = await _attempt(page, () async {
    await act();
    if (!isWaitedFor) finish();
  }, done: done);
  isWaitedFor = false;
  if (hasWorked) finish();
}

/// Something to choose at the side of a page.
class _Drawer extends _Options {
  _Drawer(Page source, {String style = '', String around = 'over'})
    : super(_overlay(source, around), 'library-options $style') {
    page.press = press;
  }

  /// The [chosen] ones have a tick. Back leads to [onBack], or else closes it.
  void ask(String title, List<_Option> options, {Set<int> chosen = const {}, int focus = 0, Action? onBack}) => show(
    title,
    [
      for (final (index, option) in options.indexed)
        (name: option.name, on: chosen.contains(index), choose: () => choose(option)),
    ],
    look: (index) => options[index],
    focus: focus,
    onBack: onBack,
  );

  /// Asks for what [fill] needs, which can take a while.
  Future<void> load<T>(String title, Future<T> Function() find, void Function(T) fill) async {
    final request = begin(title);
    waiting(request);
    bool isWanted() => page.active && root == request;
    try {
      final found = await find();
      if (isWanted()) fill(found);
    } on Exception catch (error) {
      if (isWanted()) fail(title, error, () => load(title, find, fill));
    }
  }

  /// What there is instead of something to choose.
  void say(String title, String text) => add(begin(title), 'nothing type-body', text);

  void choose(_Option option) {
    closed();
    option.choose();
  }

  @override
  void closed() => page.back();
}

/// Several can have a tick, so it stays until somebody goes back.
class _Ticks extends _Drawer {
  _Ticks(super.source);

  @override
  void press(Key key) => key == Key.ok ? choices[at].choose() : super.press(key);

  @override
  void choose(_Option option) => option.choose();
}
