import 'package:jellyfin_api/jellyfin_api.dart';

import '../library/item_facts.dart';

/// What people can look for together.
enum PickKind { film, series }

/// How long they may take at most, as a choice.
const pickLengths = {
  PickKind.film: [
    Duration(minutes: 60),
    Duration(minutes: 90),
    Duration(minutes: 105),
    Duration(minutes: 120),
    Duration(minutes: 150),
  ],
  PickKind.series: [Duration(minutes: 30), Duration(minutes: 45), Duration(minutes: 60)],
};

/// What it is that they look for, and how long it may take at most. Null for as long as it likes.
typedef PickWish = ({PickKind kind, Duration? longest});

/// A film or a series that suits everybody who was there when it was asked for.
class Pick {
  const Pick({required this.item, required this.start, required this.versions, this.genre});

  /// What is shown of it.
  final BaseItemDto item;

  /// What begins: the film itself, a version of it that is short enough, or the first episode.
  final BaseItemDto start;

  /// The files of that which all of them may see, and which are short enough. No other counts for everybody.
  final Set<String> versions;

  /// One that all of them watch. Null when there is none.
  final String? genre;

  /// How long what begins takes. Null when the server does not know.
  Duration? get length => start.runtime;
}

/// A title as the plugin names it, before anybody knows more of it than that.
class PickAnswer {
  const PickAnswer._({required this.id, required this.start, required this.versions, required this.genre});

  /// Throws a [FormatException] for anything that the plugin would not say.
  static PickAnswer read(Object? json) => switch (json) {
    {'id': final String id, 'start': final String start, 'versions': final List<Object?> versions} => PickAnswer._(
      id: id,
      start: start,
      versions: {...versions.whereType<String>()},
      genre: switch (json['why']) {
        {'genre': final String genre} => genre,
        _ => null,
      },
    ),
    _ => throw FormatException('No title of the plugin: $json'),
  };

  final String id;
  final String start;
  final Set<String> versions;
  final String? genre;
}
