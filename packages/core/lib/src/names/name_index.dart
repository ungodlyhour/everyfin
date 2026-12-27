import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../wide_numbers.dart';
import 'number_keys.dart';
import 'plain_text.dart';

/// A title that somebody can find by its name.
class NamedTitle {
  const NamedTitle({required this.id, required this.name, required this.kind, this.year, this.libraryId});

  final String id;
  final String name;
  final BaseItemKind kind;
  final int? year;

  /// Null when nobody knows where it is.
  final String? libraryId;

  /// All that a card can show before the server has said more.
  BaseItemDto toItem() => BaseItemDto.of(id: id, name: name, type: kind, productionYear: year);
}

/// A title that fits what was typed.
class NameHit {
  const NameHit(this.title, {required this.reading, required this.word});

  final NamedTitle title;

  /// The letters that were typed, going by this title.
  final String reading;

  /// The same up to the end of the word.
  final String word;
}

/// What the names say about what is typed so far.
class NamesFound {
  const NamesFound({required this.hits, required this.next});

  /// The most likely one first.
  final List<NameHit> hits;

  /// The letters and digits that lead to some title from here.
  final Set<String> next;
}

/// When the names were asked for, and for whom.
class NamesHeader {
  const NamesHeader({required this.limit, required this.loadedAt, required this.checkedAt});

  NamesHeader._read(Map<String, Object?> json)
    : limit = json['limit']! as String,
      loadedAt = DateTime.fromMillisecondsSinceEpoch(json['loaded']! as int),
      checkedAt = DateTime.fromMillisecondsSinceEpoch(json['checked']! as int);

  /// What the person was allowed to see then.
  final String limit;

  /// When all of them came.
  final DateTime loadedAt;

  /// When the server last said what is new.
  final DateTime checkedAt;

  Map<String, Object?> _write() => {
    'limit': limit,
    'loaded': loadedAt.millisecondsSinceEpoch,
    'checked': checkedAt.millisecondsSinceEpoch,
  };
}

/// The names of thousands of titles, to be looked through between two frames. It is one piece of memory, and the same as
/// the file it is kept in, so that nothing has to be read title by title when it is needed.
///
/// All names stand one after the other as plain text. Whoever looks for one goes through the words once.
class NameIndex {
  NameIndex._(this.header, this._libraries, this._text, this._places, this._titles) {
    final words = <int>[];
    final ends = <int>[];
    var before = Plain.titleEnd;
    for (var at = 0; at < _text.length; at++) {
      final sign = _text[at];
      if (sign == Plain.titleEnd) {
        ends.add(at);
      } else if (sign > Plain.space && before <= Plain.space) {
        words.add(at);
      }
      before = sign;
    }
    _words = Uint32List.fromList(words);
    _ends = Uint32List.fromList(ends);
  }

  static const _mark = [0x4e, 0x41, 0x4d, 0x31];
  static const _intSize = 4;
  static const _idSize = 16;

  /// Of what stands before the name: the ID, the kind, the library and the year.
  static const _factsSize = _idSize + 4;
  static const _nowhere = 0xff;

  /// The place of a kind in here is what the file has for it.
  static const kinds = [
    BaseItemKind.movie,
    BaseItemKind.series,
    BaseItemKind.boxSet,
    BaseItemKind.musicArtist,
    BaseItemKind.musicAlbum,
    BaseItemKind.playlist,
    BaseItemKind.tvChannel,
    BaseItemKind.book,
    BaseItemKind.musicVideo,
  ];

  /// Null when [bytes] are something else, or from another version of the app.
  static NameIndex? read(Uint8List bytes) {
    const intro = _intSize * 5;
    if (bytes.length < intro || _mark.indexed.any((at) => bytes[at.$1] != at.$2)) {
      return null;
    }

    final data = ByteData.sublistView(bytes);
    final [header, text, count, titles] = [for (var at = 1; at < 5; at++) data.getUint32(at * _intSize, Endian.little)];
    final textAt = intro + header;
    final placesAt = textAt + text;
    final titlesAt = placesAt + count * _intSize;
    if (titlesAt + titles != bytes.length) {
      return null;
    }

    try {
      final facts = jsonDecode(utf8.decode(Uint8List.sublistView(bytes, intro, textAt))) as Map<String, Object?>;
      return NameIndex._(
        NamesHeader._read(facts),
        [...(facts['libraries']! as List<Object?>).cast<String>()],
        Uint8List.sublistView(bytes, textAt, placesAt),
        ByteData.sublistView(bytes, placesAt, titlesAt),
        Uint8List.sublistView(bytes, titlesAt),
      );
    } on FormatException {
      return null;
    }
  }

  final NamesHeader header;
  final List<String> _libraries;
  final Uint8List _text;

  /// Where each word begins in [_text], and where the names of each title end.
  late final Uint32List _words;
  late final Uint32List _ends;

  /// Where each title is in [_titles].
  final ByteData _places;
  final Uint8List _titles;
  late final _titleData = ByteData.sublistView(_titles);

  int get length => _places.lengthInBytes ~/ _intSize;

  /// In bytes.
  int get size => _text.length + _titles.length;

  /// The digit that is on the same key as each letter, and that of each digit itself.
  static final _keyOf = _spreadKeys();

  static Uint8List _spreadKeys() {
    final keys = Uint8List(0x100);
    for (var digit = 0; digit <= 9; digit++) {
      for (final unit in ['$digit', ...lettersOn('$digit').split('')]) {
        if (unit.isNotEmpty) {
          keys[unit.codeUnitAt(0)] = Plain.zero + digit;
        }
      }
    }
    return keys;
  }

  int _placeOf(int entry) => _places.getUint32(entry * _intSize, Endian.little);

  ({int from, int to}) _extentOf(int entry) =>
      (from: _placeOf(entry), to: entry + 1 < length ? _placeOf(entry + 1) : _titles.length);

  NamedTitle _titleAt(int entry) {
    final (from: at, to: end) = _extentOf(entry);
    final [kind, library, low, high] = _titles.sublist(at + _idSize, at + _factsSize);
    final year = low | high << 8;
    return NamedTitle(
      id: _idAt(at),
      name: utf8.decode(Uint8List.sublistView(_titles, at + _factsSize, end)),
      kind: kinds[kind],
      year: year == 0 ? null : year,
      libraryId: library == _nowhere ? null : _libraries[library],
    );
  }

  String _idAt(int place) => [
    for (final byte in Uint8List.sublistView(_titles, place, place + _idSize)) byte.toRadixString(16).padLeft(2, '0'),
  ].join();

  Set<String>? _firstIds;
  Set<int> _first = const {};

  /// Where [ids] are. They are the same ones for as long as somebody types.
  Set<int> _entriesOf(Set<String> ids) {
    if (identical(ids, _firstIds)) {
      return _first;
    }

    _firstIds = ids;
    final starts = {
      for (final id in ids)
        if (_bytesOf(id) case final Uint8List bytes) ByteData.sublistView(bytes).getUint32(0),
    };
    return _first = starts.isEmpty
        ? const {}
        : {
            for (var entry = 0; entry < length; entry++)
              // To write down every ID would take much longer.
              if (_placeOf(entry) case final at
                  when starts.contains(_titleData.getUint32(at)) && ids.contains(_idAt(at)))
                entry,
          };
  }

  /// The [most] titles with a word that begins with what is [typed], in one library or in all of them.
  ///
  /// First comes what is called just that, then what begins with it, and then what has it further on. Among those that
  /// fit equally well [first] comes first, and then the order in which the titles came, which is how often they are
  /// played.
  NamesFound find(String typed, {int most = shelfLimit, String? libraryId, Set<String> first = const {}}) {
    final wish = _Wish.of(typed);
    final library = libraryId == null ? null : _libraries.indexOf(libraryId);
    if (wish == null || library == -1) {
      return const NamesFound(hits: [], next: {});
    }

    final favoured = _entriesOf(first);
    final ranks = [for (var rank = 0; rank < _Rank.count; rank++) <_Match>[]];
    final next = Uint8List(0x100);
    final canBegin = wish.beginnings;
    final text = _text;
    var entry = 0;
    var best = _Rank.none;
    late _Match match;
    // Libraries can share a folder, and then they have the same titles.
    final found = <int>{};
    void note() {
      if (best != _Rank.none && ranks[best].length < most && found.add(_shortIdAt(match.entry))) {
        ranks[best].add(match);
      }
      best = _Rank.none;
    }

    for (final start in _words) {
      final end = canBegin[text[start]] ? wish.match(text, start) : -1;
      if (end < 0) {
        continue;
      }

      if (start > _ends[entry]) {
        note();
        while (start > _ends[entry]) {
          entry++;
        }
      }
      if (library != null && _libraryOf(entry) != library) {
        continue;
      }

      wish.noteNext(text, end, next);
      final isStart = start == 0 || text[start - 1] != Plain.space;
      final rank = _Rank.of(
        isWhole: isStart && text[end] <= Plain.nameEnd,
        isStart: isStart,
        isFavoured: favoured.contains(entry),
      );
      if (rank < best) {
        best = rank;
        match = (entry: entry, start: start, end: end);
      }
    }
    note();
    return NamesFound(
      hits: [for (final match in ranks.expand((matches) => matches).take(most)) _hitOf(match)],
      next: {
        for (final (unit, isThere) in next.indexed)
          if (isThere != 0) String.fromCharCode(unit),
      },
    );
  }

  /// Half of the ID, which no two titles share.
  int _shortIdAt(int entry) => _titleData.getWide(_placeOf(entry) + _idSize ~/ 2);

  int _libraryOf(int entry) => _titles[_placeOf(entry) + _idSize + 1];

  NameHit _hitOf(_Match match) {
    var end = match.end;
    while (_text[end] > Plain.space) {
      end++;
    }
    return NameHit(_titleAt(match.entry), reading: _say(match.start, match.end), word: _say(match.start, end));
  }

  String _say(int start, int end) =>
      String.fromCharCodes([for (final sign in _text.getRange(start, end)) sign <= Plain.space ? Plain.space : sign]);

  /// The words of every name there is, the most likely title first.
  Iterable<List<String>> get names => String.fromCharCodes(_text)
      .replaceAll(String.fromCharCode(Plain.articleEnd), ' ')
      .split(RegExp('[${String.fromCharCodes([Plain.titleEnd, Plain.nameEnd])}]+'))
      .where((name) => name.isNotEmpty)
      .map((name) => name.split(' '));
}

/// One place in the text of a [NameIndex].
typedef _Match = ({int entry, int start, int end});

/// How well a title fits, the best first.
abstract final class _Rank {
  static const count = 5;
  static const none = count;

  static int of({required bool isWhole, required bool isStart, required bool isFavoured}) => switch (isStart) {
    _ when isWhole => 0,
    true => isFavoured ? 1 : 2,
    false => isFavoured ? 3 : 4,
  };
}

/// What somebody types, sign by sign. Spaces need not be typed, and count only at the end: there the word is over.
class _Wish {
  _Wish._(this._signs, this._keys, {required this.isWordOver});

  /// Null when none of it can be in a name here, such as letters of another alphabet.
  static _Wish? of(String typed) {
    final signs = <int>[];
    final keys = <int>[];
    final letters = StringBuffer();
    void spell() {
      for (final unit in plainWords(letters.toString()).join().codeUnits) {
        signs.add(unit);
        keys.add(_none);
      }
      letters.clear();
    }

    for (final unit in typed.codeUnits) {
      if (digitOfKey(unit) case final int digit) {
        spell();
        signs.add(Plain.zero + digit);
        keys.add(Plain.zero + digit);
      } else {
        letters.writeCharCode(unit);
      }
    }
    spell();
    return signs.isEmpty || !_isKnown(typed)
        ? null
        : _Wish._(Uint8List.fromList(signs), Uint8List.fromList(keys), isWordOver: typed.endsWith(' '));
  }

  static final _letter = RegExp(r'\p{L}', unicode: true);

  /// A name in another alphabet may have a word in this one as well, which is not what somebody types then.
  static bool _isKnown(String typed) =>
      typed.runes.map(String.fromCharCode).where(_letter.hasMatch).every((letter) => plainWords(letter).isNotEmpty);

  static const _none = 0xff;

  final Uint8List _signs;

  /// The number key that each sign came from.
  final Uint8List _keys;
  final bool isWordOver;

  /// Which signs it can begin with. Most words are passed over by that.
  List<bool> get beginnings => [
    for (var sign = 0; sign < 0x100; sign++) sign == _signs.first || NameIndex._keyOf[sign] == _keys.first,
  ];

  static bool _isBetween(int sign) => sign == Plain.space || sign == Plain.articleEnd;

  /// Whether the word at [start] begins with this. Returns where that ends, or -1.
  int match(Uint8List text, int start) {
    final keyOf = NameIndex._keyOf;
    final count = _signs.length;
    var at = start;
    var typed = 0;
    while (typed < count) {
      final sign = text[at];
      final key = _keys[typed];
      if (sign == _signs[typed] || keyOf[sign] == key) {
        at++;
        typed++;
      } else if (typed > 0 && key == Plain.zero && _isZeroSpace(text, at, isLast: typed == count - 1)) {
        typed++;
      } else if (_isBetween(sign)) {
        at++;
      } else {
        return -1;
      }
    }
    return isWordOver && text[at] > Plain.space ? -1 : at;
  }

  /// Zero is also the space of a telephone, but not before the first word. Before a name goes on with a real one it is that.
  static bool _isZeroSpace(Uint8List text, int at, {required bool isLast}) {
    final sign = text[at];
    return sign <= Plain.nameEnd ? isLast : (_isBetween(sign) ? text[at + 1] != Plain.zero : _isBetween(text[at - 1]));
  }

  /// Marks what can be typed after a match that ends at [end].
  void noteNext(Uint8List text, int end, Uint8List next) {
    final sign = text[end];
    if (sign > Plain.space) {
      next[sign] = 1;
    } else if (sign > Plain.nameEnd) {
      next[text[end + 1]] = 1;
    }
  }
}

typedef _Record = ({Uint8List text, Uint8List title});

/// Packs what a [NameIndex] reads, out of several lists, each with what matters most at its beginning.
class NameIndexBuilder {
  /// To change [old], its libraries have to keep their places.
  NameIndexBuilder([NameIndex? old]) : _libraries = [...?old?._libraries];

  final List<String> _libraries;
  final _lists = <List<_Record>>[];

  int get length => _lists.fold(0, (sum, list) => sum + list.length);

  /// What is added from here on is as important as what the lists before begin with.
  void beginList() => _lists.add([]);

  /// Leaves out what nobody could type, or this app does not know.
  void add(NamedTitle title, {Iterable<String> otherNames = const []}) {
    final id = _bytesOf(title.id);
    final kind = NameIndex.kinds.indexOf(title.kind);
    final names = [
      for (final name in {title.name, ...otherNames}) plainWords(name),
    ].where((words) => words.isNotEmpty).toList();
    if (id == null || kind < 0 || names.isEmpty) {
      return;
    }

    final text = BytesBuilder();
    final known = <String>[];
    for (final words in names) {
      final joined = words.join();
      // A sort name is mostly the same without its article.
      if (!known.any((other) => other.endsWith(joined))) {
        text
          ..add(packWords(words))
          ..addByte(Plain.nameEnd);
        known.add(joined);
      }
    }
    final year = title.year ?? 0;
    final record = BytesBuilder()
      ..add(id)
      ..add([kind, _placeOf(title.libraryId), year & 0xff, year >> 8 & 0xff])
      ..add(utf8.encode(title.name));
    _lists.last.add((text: (text..addByte(Plain.titleEnd)).toBytes(), title: record.toBytes()));
  }

  /// Everything in [index] that is not among [without], as a list of its own.
  void addAll(NameIndex index, {Set<String> without = const {}}) {
    beginList();
    var start = 0;
    for (final (entry, last) in index._ends.indexed) {
      final end = last + 1;
      final (:from, :to) = index._extentOf(entry);
      if (without.isEmpty || !without.contains(index._idAt(from))) {
        _lists.last.add((
          text: Uint8List.sublistView(index._text, start, end),
          title: Uint8List.sublistView(index._titles, from, to),
        ));
      }
      start = end;
    }
  }

  /// Takes from all lists in turns.
  Iterable<_Record> _mix() sync* {
    final longest = _lists.fold(0, (longest, list) => max(longest, list.length));
    for (var place = 0; place < longest; place++) {
      for (final list in _lists) {
        if (place < list.length) {
          yield list[place];
        }
      }
    }
  }

  Uint8List pack(NamesHeader header) {
    final facts = utf8.encode(jsonEncode({...header._write(), 'libraries': _libraries}));
    final text = BytesBuilder(copy: false);
    final titles = BytesBuilder(copy: false);
    final places = ByteData(length * NameIndex._intSize);
    for (final (entry, record) in _mix().indexed) {
      places.setUint32(entry * NameIndex._intSize, titles.length, Endian.little);
      text.add(record.text);
      titles.add(record.title);
    }
    final sizes = ByteData(NameIndex._intSize * 4);
    for (final (at, size) in [facts.length, text.length, length, titles.length].indexed) {
      sizes.setUint32(at * NameIndex._intSize, size, Endian.little);
    }
    final bytes = BytesBuilder(copy: false)
      ..add(NameIndex._mark)
      ..add(Uint8List.sublistView(sizes))
      ..add(facts)
      ..add(text.takeBytes())
      ..add(Uint8List.sublistView(places))
      ..add(titles.takeBytes());
    return bytes.takeBytes();
  }

  int _placeOf(String? libraryId) {
    if (libraryId == null) {
      return NameIndex._nowhere;
    }

    final known = _libraries.indexOf(libraryId);
    if (known >= 0 || _libraries.length == NameIndex._nowhere) {
      return known >= 0 ? known : NameIndex._nowhere;
    }

    _libraries.add(libraryId);
    return _libraries.length - 1;
  }
}

/// The ID of 32 signs that the server has for everything. Null when it is something else.
Uint8List? _bytesOf(String id) {
  if (id.length != NameIndex._idSize * 2) {
    return null;
  }

  final bytes = Uint8List(NameIndex._idSize);
  for (var at = 0; at < bytes.length; at++) {
    final byte = int.tryParse(id.substring(at * 2, at * 2 + 2), radix: 16);
    if (byte == null) {
      return null;
    }

    bytes[at] = byte;
  }
  return bytes;
}
