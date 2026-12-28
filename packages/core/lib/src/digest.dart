import 'dart:convert';

/// The same few letters for the same [text], today and after an update. This is the lower 48 bits of FNV-1a with 64, in two
/// halves, so that no number on the way is too large for JavaScript.
String digest(String text) {
  const half = 0x1000000;
  var (high, low) = (0x9ce484, 0x222325);
  for (final byte in utf8.encode(text)) {
    // Times 2^40 + 0x1b3, of which the first part moves eight bits of the lower half into the upper one.
    final mixed = low ^ byte;
    final product = mixed * 0x1b3;
    high = (high * 0x1b3 + product ~/ half + (mixed & 0xff) * 0x10000) % half;
    low = product % half;
  }
  return (high * half + low).toRadixString(16);
}
