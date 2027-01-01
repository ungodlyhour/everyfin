import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'ports.dart';

/// Does it by itself, for browsers from before 2022, which unpack nothing for a page.
class OwnInflater implements Inflater {
  /// How long to work before the screen may move again. A book is many files, and each is read right after this.
  static const _slice = Duration(milliseconds: 20);

  final _busy = Stopwatch()..start();

  @override
  Future<Uint8List> inflate(Uint8List packed, {required int limit}) async {
    if (_busy.elapsed > _slice) {
      await Future<void>.delayed(Duration.zero);
      _busy.reset();
    }
    return _Unpacking(packed, limit).run();
  }
}

/// Nothing after this can be read.
class _Broken implements Exception {
  const _Broken();
}

/// One file on its way out of its packing, as RFC 1951 has it.
class _Unpacking {
  _Unpacking(this._packed, this._limit) : _result = Uint8List(min(_limit, _packed.length * _usualRatio));

  static const _usualRatio = 4;
  static const _end = 256;

  /// How long a piece is that is there already, and how far back it is: how many bits say more, and from which number on.
  static final _lengthBits = [for (var i = 0; i < 28; i++) i < 8 ? 0 : i ~/ 4 - 1, 0];
  static final _lengths = [..._sum(_lengthBits.take(28), from: 3), 258];
  static final _distanceBits = [for (var i = 0; i < 30; i++) i < 4 ? 0 : i ~/ 2 - 1];
  static final _distances = _sum(_distanceBits, from: 1);

  static List<int> _sum(Iterable<int> bits, {required int from}) {
    var next = from;
    return [for (final count in bits) (next += 1 << count) - (1 << count)];
  }

  /// In this order come the lengths of the codes that the lengths of all others are written in.
  static const _order = [
    16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15, //
  ];

  static final _usualLetters = _Code([
    for (final (length, count) in const [(8, 144), (9, 112), (7, 24), (8, 8)]) ...List.filled(count, length),
  ]);
  static final _usualDistances = _Code(List.filled(30, 5));

  final Uint8List _packed;
  final int _limit;
  Uint8List _result;
  int _length = 0;

  int _at = 0;
  int _hold = 0;
  int _bits = 0;

  /// As much as can be read.
  Uint8List run() {
    try {
      var isLast = false;
      while (!isLast && _length < _limit) {
        isLast = _take(1) == 1;
        switch (_take(2)) {
          case 0:
            _copy();
          case 1:
            _unpack(_usualLetters, _usualDistances);
          case 2:
            final (letters, distances) = _readCodes();
            _unpack(letters, distances);
          case _:
            throw const _Broken();
        }
      }
    } on _Broken {
      // What came out so far is all there is.
    }
    return Uint8List.sublistView(_result, 0, _length);
  }

  int _take(int count) {
    while (_bits < count) {
      if (_at == _packed.length) {
        throw const _Broken();
      }

      _hold |= _packed[_at++] << _bits;
      _bits += 8;
    }
    final value = _hold & (1 << count) - 1;
    _hold >>= count;
    _bits -= count;
    return value;
  }

  int _read(_Code code) {
    while (_bits < _Code.longest && _at < _packed.length) {
      _hold |= _packed[_at++] << _bits;
      _bits += 8;
    }
    final found = code.find(_hold);
    final length = found & _Code.longest;
    if (length == 0 || length > _bits) {
      throw const _Broken();
    }

    _hold >>= length;
    _bits -= length;
    return found >> 4;
  }

  /// Makes room for [count] more. Returns how many of them there may be.
  int _makeRoom(int count) {
    final wanted = min(_limit, _length + count);
    if (wanted > _result.length) {
      _result = Uint8List(min(_limit, max(wanted, _result.length * 2)))..setRange(0, _length, _result);
    }
    return wanted - _length;
  }

  /// A block that was not packed, which begins with a whole byte.
  void _copy() {
    _at -= _bits >> 3;
    _hold = _bits = 0;
    final length = _take(16);
    if (length != _take(16) ^ 0xffff) {
      throw const _Broken();
    }

    final here = _makeRoom(min(length, _packed.length - _at));
    _result.setRange(_length, _length + here, _packed, _at);
    _length += here;
    _at += here;
    if (here < length) {
      throw const _Broken();
    }
  }

  (_Code, _Code) _readCodes() {
    final letters = _take(5) + 257;
    final distances = _take(5) + 1;
    final own = List.filled(_order.length, 0);
    for (final place in _order.take(_take(4) + 4)) {
      own[place] = _take(3);
    }
    final code = _Code(own);
    final lengths = <int>[];
    while (lengths.length < letters + distances) {
      final symbol = _read(code);
      if (symbol == 16 && lengths.isEmpty) {
        throw const _Broken();
      }

      switch (symbol) {
        case 16:
          lengths.addAll(List.filled(3 + _take(2), lengths.last));
        case 17:
          lengths.addAll(List.filled(3 + _take(3), 0));
        case 18:
          lengths.addAll(List.filled(11 + _take(7), 0));
        case _:
          lengths.add(symbol);
      }
    }
    return (_Code(lengths.sublist(0, letters)), _Code(lengths.sublist(letters, letters + distances)));
  }

  void _unpack(_Code letters, _Code distances) {
    while (_length < _limit) {
      final symbol = _read(letters);
      if (symbol < _end) {
        if (_length == _result.length) {
          _makeRoom(1);
        }
        _result[_length++] = symbol;
        continue;
      }

      if (symbol == _end) {
        return;
      }

      final piece = symbol - _end - 1;
      if (piece >= _lengths.length) {
        throw const _Broken();
      }

      final length = _lengths[piece] + _take(_lengthBits[piece]);
      final back = _read(distances);
      if (back >= _distances.length) {
        throw const _Broken();
      }

      final distance = _distances[back] + _take(_distanceBits[back]);
      if (distance > _length) {
        throw const _Broken();
      }

      // One by one, because a piece may go on into what it makes itself.
      for (var left = _makeRoom(length); left > 0; left--) {
        _result[_length] = _result[_length - distance];
        _length++;
      }
    }
  }
}

/// Which bits stand for what. Short ones are for what is there often.
class _Code {
  /// By how many bits each symbol has. None stands for a symbol that is not there.
  _Code(List<int> lengths) {
    for (final length in lengths) {
      _counts[length]++;
    }
    _counts[0] = 0;
    final next = List.filled(longest + 1, 0);
    final starts = List.filled(longest + 1, 0);
    var left = 1;
    for (var length = 1; length <= longest; length++) {
      left = left * 2 - _counts[length];
      if (left < 0) {
        throw const _Broken();
      }

      next[length] = next[length - 1] + _counts[length - 1] << 1;
      starts[length] = starts[length - 1] + _counts[length - 1];
    }
    _symbols = Uint16List(lengths.length);
    for (final (symbol, length) in lengths.indexed) {
      if (length == 0) {
        continue;
      }

      _symbols[starts[length]++] = symbol;
      final code = next[length]++;
      if (length > _quick) {
        continue;
      }

      var turned = 0;
      for (var bit = 0; bit < length; bit++) {
        turned |= (code >> bit & 1) << length - 1 - bit;
      }
      for (var at = turned; at < _table.length; at += 1 << length) {
        _table[at] = symbol << 4 | length;
      }
    }
  }

  static const longest = 15;

  /// Codes of up to so many bits are found at once.
  static const _quick = 10;

  final _table = Uint16List(1 << _quick);
  final _counts = Uint16List(longest + 1);
  late final Uint16List _symbols;

  /// What the next [bits] stand for and, in the last four bits, how many they are. That is 0 when they are nothing.
  int find(int bits) {
    final quick = _table[bits & _table.length - 1];
    if (quick != 0) {
      return quick;
    }

    var code = 0;
    var first = 0;
    var index = 0;
    for (var length = 1; length <= longest; length++) {
      code |= bits >> length - 1 & 1;
      final count = _counts[length];
      if (code - first < count) {
        return _symbols[index + code - first] << 4 | length;
      }

      index += count;
      first = first + count << 1;
      code <<= 1;
    }
    return 0;
  }
}
