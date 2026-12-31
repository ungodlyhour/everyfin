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
