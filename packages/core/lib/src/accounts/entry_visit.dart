import 'dart:typed_data';

import '../constants.dart';
import '../ports.dart';
import 'entry.dart';
import 'entry_code.dart';
import 'entry_pair.dart';
import 'letter_key.dart';

/// A phone that has read the [EntryCode] of a device and speaks with it: `EntryWait` is the other side.
class EntryVisit {
  EntryVisit._(this._code, this._pair, {required LetterBoxes boxes, required bool isAtHome})
    : _boxes = boxes,
      _isAtHome = isAtHome;

  final EntryCode _code;
  final EntryPair _pair;
  final LetterBoxes _boxes;

  /// Whether the phone gets to the device by itself.
  final bool _isAtHome;

  /// The device shows it as well. Anybody can make a code for a device of theirs and send it to somebody, so nobody tells it
  /// anything before somebody has seen that it is the same.
  String get number => _pair.number;

  /// Agrees with the device on a number. Null when it does not answer.
  static Future<EntryVisit?> begin(EntryCode code, {required LetterBoxes boxes}) async {
    final half = LetterKey.draw();
    final promise = code.key.seal(EntryPromise(EntryPair.promise(code.key, half)).toText());
    Uint8List? read(Uint8List answer) => switch (EntryWord.tryParse(code.key.back.open(answer) ?? '')) {
      EntryHalf(:final half) => half,
      _ => null,
    };
    final near = await _bring(code, promise, boxes: boxes, isAtHome: true, read: read);
    final ofDevice = near ?? await _bring(code, promise, boxes: boxes, isAtHome: false, read: read);
    if (ofDevice == null) {
      return null;
    }

    final pair = EntryPair(code.key, ofPhone: half, ofDevice: ofDevice);
    final visit = EntryVisit._(code, pair, boxes: boxes, isAtHome: near != null);
    return await visit._say(code.key.seal(EntryHalf(half).toText())) ? visit : null;
  }

  /// Returns whether the device has heard the [word]: an [EntryMatch] first, and then the [EntryAnswer].
  Future<bool> tell(EntryWord word) => _say(_pair.key.seal(word.toText()));

  /// A phone can leave the network at home meanwhile.
  Future<bool> _say(Uint8List letter) async =>
      (_isAtHome && await _bring(_code, letter, boxes: _boxes, isAtHome: true, read: _isHeard) != null) ||
      await _bring(_code, letter, boxes: _boxes, isAtHome: false, read: _isHeard) != null;

  /// The device says nothing to it.
  static bool? _isHeard(Uint8List answer) => answer.isEmpty ? true : null;

  /// To all addresses of the device at once, as nobody knows which of its networks this phone is in. The device reads the same
  /// letter only once. Where that does not get there, our meeting point hands it on, which cannot read it.
  ///
  /// In another network something else can be at such an address and answer. [read] returns null for that.
  static Future<T?> _bring<T extends Object>(
    EntryCode code,
    Uint8List letter, {
    required LetterBoxes boxes,
    required bool isAtHome,
    required T? Function(Uint8List answer) read,
  }) => Stream.fromFutures([
    for (final place in [...code.addresses.map((address) => 'http://$address'), if (!isAtHome) meetingAddress])
      boxes
          .deliver(Uri.parse('$place/${code.key.name}'), letter)
          .timeout(isAtHome ? letterLimitAtHome : letterLimit, onTimeout: () => null)
          .then((answer) => answer == null ? null : read(answer)),
  ]).firstWhere((answer) => answer != null, orElse: () => null);
}
