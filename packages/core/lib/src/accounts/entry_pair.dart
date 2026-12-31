import 'dart:typed_data';

import 'letter_key.dart';

/// What a phone and a device have made up together, after the phone has read the code of the device: a number that both show, so
/// that somebody can see that it is these two, and a key for whatever the phone says after that.
///
/// Each of them draws one half. The phone promises its own before it hears that of the device, and shows it only afterwards. So
/// nobody between the two, not even with codes for both, can choose halves until the numbers are the same.
class EntryPair {
  EntryPair._(this.key, this.number);

  factory EntryPair(LetterKey code, {required Uint8List ofPhone, required Uint8List ofDevice}) {
    final both = [...ofPhone, ...ofDevice];
    final [high, middle, low, ...] = code.prove('number', both);
    final number = ((high << 16) + (middle << 8) + low) % _numbers;
    return EntryPair._(
      LetterKey(Uint8List.sublistView(code.prove('pair', both), 0, LetterKey.length)),
      '$number'.padLeft(_digits, '0'),
    );
  }

  static const _digits = 4;
  static const _numbers = 10000;

  final LetterKey key;

  /// Four digits.
  final String number;

  /// What the phone says of its half before it shows it.
  static String promise(LetterKey code, Uint8List half) =>
      [for (final byte in code.prove('promise', half)) byte.toRadixString(16).padLeft(2, '0')].join();
}
