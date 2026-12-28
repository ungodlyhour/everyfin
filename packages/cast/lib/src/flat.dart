import 'dart:convert';
import 'dart:typed_data';

// Times are two little-endian words, also when compiled for browsers.
const _wordSpan = 0x100000000;

/// The part of FlatBuffers used by FCast. Tables refer forward to their children, and by a signed distance back to
/// their list of field offsets. A missing field has offset zero, or is past the end of that list.
class Flat {
  Flat(this.fields);

  final List<Object?> fields;

  Uint8List write() {
    final writer = _Writer();
    writer.child(0, this);
    return Uint8List.sublistView(writer.bytes, 0, writer.end);
  }
}

/// Leave room for the widest field at each place. These tables have only a handful of fields.
class _Writer {
  Uint8List bytes = Uint8List(256);
  late ByteData data = ByteData.sublistView(bytes);
  int end = 4;

  int _take(int length, {int alignment = 4}) {
    final start = (end + alignment - 1) & -alignment;
    end = start + length;
    if (end > 512 * 1024) {
      throw const FormatException('FCast message too long');
    }
    if (end > bytes.length) {
      bytes = Uint8List(1 << (end - 1).bitLength)..setAll(0, bytes);
      data = ByteData.sublistView(bytes);
    }
    return start;
  }

  void child(int at, Object value) {
    switch (value) {
      case String():
        final text = utf8.encode(value);
        final start = _take(5 + text.length);
        data.setUint32(at, start - at, Endian.little);
        data.setUint32(start, text.length, Endian.little);
        bytes.setAll(start + 4, text);
      case List<Object>():
        final start = _take(4 + 4 * value.length);
        data.setUint32(at, start - at, Endian.little);
        data.setUint32(start, value.length, Endian.little);
        for (final (i, item) in value.indexed) {
          child(start + 4 + i * 4, item);
        }
      case Flat(:final fields):
        final size = 4 + 2 * fields.length;
        final index = _take(size, alignment: 2);
        final length = 8 + 8 * fields.length;
        final start = _take(length, alignment: 8);
        data.setUint32(at, start - at, Endian.little);
        data.setUint32(start, start - index, Endian.little);
        data.setUint16(index, size, Endian.little);
        data.setUint16(index + 2, length, Endian.little);
        for (final (i, field) in fields.indexed) {
          if (field == null) {
            continue;
          }
          final offset = 8 + 8 * i;
          data.setUint16(index + 4 + 2 * i, offset, Endian.little);
          switch (field) {
            case int():
              data.setUint8(start + offset, field);
            case double():
              data.setFloat32(start + offset, field, Endian.little);
            case Duration():
              data.setUint32(start + offset, field.inMicroseconds % _wordSpan, Endian.little);
              data.setUint32(start + offset + 4, field.inMicroseconds ~/ _wordSpan, Endian.little);
            default:
              child(start + offset, field);
          }
        }
      default:
        throw ArgumentError.value(value);
    }
  }
}

class FlatReader {
  FlatReader._(this._data, this._start);

  factory FlatReader(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    return FlatReader._(data, data.getUint32(0, Endian.little));
  }

  final ByteData _data;
  final int _start;

  int _short(int at) => _data.getUint16(at, Endian.little);
  int _word(int at) => _data.getUint32(at, Endian.little);
  int _child(int at) => at + _word(at);

  int? _field(int i) {
    final index = _start - _data.getInt32(_start, Endian.little);
    final entry = 4 + 2 * i;
    final offset = entry < _short(index) ? _short(index + entry) : 0;
    return offset == 0 ? null : _start + offset;
  }

  int byte(int i) => switch (_field(i)) {
    null => 0,
    final at => _data.getUint8(at),
  };
  double number(int i) => switch (_field(i)) {
    null => 0,
    final at => _data.getFloat32(at, Endian.little),
  };
  int? micros(int i) => switch (_field(i)) {
    null => null,
    final at => _word(at + 4) * _wordSpan + _word(at),
  };
  FlatReader? table(int i) => switch (_field(i)) {
    null => null,
    final at => FlatReader._(_data, _child(at)),
  };
  FlatReader? element(int i, int index) {
    final field = _field(i);
    if (field == null) {
      return null;
    }
    final vector = _child(field);
    if (index >= _word(vector)) {
      return null;
    }
    return FlatReader._(_data, _child(vector + 4 + index * 4));
  }

  String? text(int i) => switch (_field(i)) {
    null => null,
    final at => _text(at),
  };

  String _text(int at, {int limit = 32000}) {
    final start = _child(at);
    final length = _word(start);
    if (length > limit || _data.getUint8(start + 4 + length) != 0) {
      throw const FormatException('Bad FCast string');
    }
    return utf8.decode(Uint8List.sublistView(_data, start + 4, start + 4 + length));
  }

  Set<String> formats(int i) {
    final field = _field(i);
    if (field == null) {
      return {};
    }
    final start = _child(field);
    final count = _word(start);
    if (count > 128) {
      throw const FormatException('Too many formats');
    }
    return {for (var j = 0; j < count; j++) _text(start + 4 + 4 * j, limit: 64)};
  }
}
