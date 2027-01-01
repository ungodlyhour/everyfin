import 'dart:math';

import 'remote.dart' show Key;

/// What the remote can be on above the rows of a page, in lines below each other: what the page is about, what to do with
/// it, and what there is to settle before that. They are the columns of the first row of the `Remote`.
class Stops<T> {
  final elements = <T>[];
  final _names = <String>[];
  final _acts = <void Function()>[];
  final _starts = <int>[];

  /// Where somebody was last in each line, and what that was called for when it is there again.
  final _latest = <int?>[];
  Set<String> _kept = const {};

  /// What is added from here on is in a line of its own.
  void line() {
    _starts.add(elements.length);
    _latest.add(null);
  }

  void add(String name, T element, void Function() act) {
    if (_kept.contains(name)) _latest.last = elements.length;
    _names.add(name);
    elements.add(element);
    _acts.add(act);
  }

  void clear() {
    _kept = {..._latest.nonNulls.map(nameAt)};
    for (final list in [elements, _names, _acts, _starts, _latest]) {
      list.clear();
    }
  }

  String nameAt(int at) => _names[at];

  /// Null without one of that [name].
  int? find(String? name) => switch (_names.indexOf(name ?? '')) {
    < 0 => null,
    final at => at,
  };

  void choose(int at) => _acts[at]();

  /// Where [key] leads to from [at]. Null where it leads to what is around them.
  int? lead(int at, Key key) {
    final line = _starts.lastIndexWhere((start) => start <= at);
    final isLast = line + 1 == _starts.length;
    final next = switch (key) {
      Key.left => max(at - 1, _starts[line]),
      Key.right => min(at + 1, (isLast ? elements.length : _starts[line + 1]) - 1),
      Key.up when line > 0 => _latest[line - 1] ?? _starts[line - 1],
      Key.down when !isLast => _latest[line + 1] ?? _starts[line + 1],
      _ => null,
    };
    _latest[line] = at;
    return next;
  }
}
