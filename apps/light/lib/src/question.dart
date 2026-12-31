part of 'pages.dart';

/// A question in the middle, over what somebody was doing there: askQuestion in the client. Back is no answer.
void _ask(Page page, String title, {String? detail, required List<(String, Action)> answers}) {
  final asking = _overlay(page, 'asking');
  final panel = add(asking.root, 'question');
  add(panel, 'type-title', title);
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

/// Has the page wait for an answer of the server. Back still works, and a second OK begins nothing twice. Null once somebody
/// has left, and after a failure, which it tells about.
Future<T?> _hold<T>(Page page, Future<T> Function() work, String Function(Exception) describe) async {
  if (page.saving) return null;
  page.saving = true;
  final giveBack = page.lend((key) {
    if (key == Key.back) page.back();
  });
  T? answer;
  Exception? failure;
  try {
    answer = await work();
  } on Exception catch (error) {
    failure = error;
  }
  page.saving = false;
  if (!page.active) return null;
  giveBack();
  if (failure != null) _notice(page, describe(failure));
  return answer;
}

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
