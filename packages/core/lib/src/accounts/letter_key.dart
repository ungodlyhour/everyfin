import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cast/cast.dart' show Digest;

/// What two devices share of which one has shown it to the other. With it they find each other, and nobody between them can
/// read or change what one writes to the other.
///
/// It is all made of HMAC with SHA-256, which every browser has too: over a number that goes up it gives the noise that hides
/// the text, and over the hidden text it gives the seal.
class LetterKey {
  LetterKey(this.bytes) : assert(bytes.length == length, 'Not a key');

  factory LetterKey.random() => LetterKey(draw());

  /// Null when [text] is no key.
  static LetterKey? tryParse(String text) {
    try {
      final bytes = base64Url.decode(base64Url.normalize(text));
      return bytes.length == length ? LetterKey(bytes) : null;
    } on FormatException {
      return null;
    }
  }

  static const length = 16;
  static const _nonceLength = length;
  static const _sealLength = 32;
  static const _blockLength = 64;

  /// Letters come in steps of this, so that nobody sees how many people are in one.
  static const _step = 1024;

  final Uint8List bytes;

  late final Uint8List _hiding = _hmac(bytes, utf8.encode('hide'));
  late final Uint8List _sealing = _hmac(bytes, utf8.encode('seal'));

  /// Where they meet. It says nothing about the key.
  late final String name = [
    for (final byte in _hmac(bytes, utf8.encode('name')).take(length)) byte.toRadixString(16).padLeft(2, '0'),
  ].join();

  /// For what the other one writes back. Nobody can pass off a letter of one direction as one of the other.
  late final LetterKey back = LetterKey(Uint8List.sublistView(_hmac(bytes, utf8.encode('back')), 0, length));

  /// What only somebody with this key can make of [text], and nothing else is the same.
  Uint8List prove(String purpose, List<int> text) =>
      _hmac(bytes, Uint8List.fromList([...utf8.encode(purpose), ...text]));

  Uint8List seal(String text) {
    final plain = utf8.encode(text);
    final padded = Uint8List((plain.length / _step).ceil() * _step)
      ..fillRange(0, (plain.length / _step).ceil() * _step, 0x20)
      ..setAll(0, plain);
    final nonce = draw();
    final body = Uint8List.fromList([...nonce, ..._hide(padded, nonce)]);
    return Uint8List.fromList([...body, ..._hmac(_sealing, body)]);
  }

  /// Null when somebody without the key has written the [letter], or changed it on its way.
  String? open(Uint8List letter) {
    if (letter.length < _nonceLength + _sealLength) {
      return null;
    }

    final body = Uint8List.sublistView(letter, 0, letter.length - _sealLength);
    final seal = Uint8List.sublistView(letter, body.length);
    final expected = _hmac(_sealing, body);
    var difference = 0;
    for (var i = 0; i < _sealLength; i++) {
      difference |= seal[i] ^ expected[i];
    }
    if (difference != 0) {
      return null;
    }

    final nonce = Uint8List.sublistView(body, 0, _nonceLength);
    return utf8.decode(_hide(Uint8List.sublistView(body, _nonceLength), nonce), allowMalformed: true).trimRight();
  }

  /// The same once more shows it again.
  Uint8List _hide(Uint8List text, Uint8List nonce) {
    final hidden = Uint8List(text.length);
    for (var start = 0, block = 0; start < text.length; start += _sealLength, block++) {
      final count = ByteData(4)..setUint32(0, block);
      final noise = _hmac(_hiding, Uint8List.fromList([...nonce, ...count.buffer.asUint8List()]));
      for (var i = start; i < min(start + _sealLength, text.length); i++) {
        hidden[i] = text[i] ^ noise[i - start];
      }
    }
    return hidden;
  }

  /// As in RFC 2104. No key here is longer than a block.
  static Uint8List _hmac(Uint8List key, Uint8List text) {
    Uint8List mix(int value) =>
        Uint8List.fromList([for (var i = 0; i < _blockLength; i++) (i < key.length ? key[i] : 0) ^ value]);
    final inner = Digest.sha256.of(Uint8List.fromList([...mix(0x36), ...text]));
    return Digest.sha256.of(Uint8List.fromList([...mix(0x5c), ...inner]));
  }

  /// As many bytes as a key has, that nobody can guess.
  static Uint8List draw() {
    final random = Random.secure();
    return Uint8List.fromList([for (var i = 0; i < length; i++) random.nextInt(256)]);
  }

  @override
  String toString() => base64Url.encode(bytes).replaceAll('=', '');
}
