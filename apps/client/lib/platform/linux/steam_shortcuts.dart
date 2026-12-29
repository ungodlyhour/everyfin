import 'dart:convert';
import 'dart:typed_data';

/// Steam's binary KeyValues. Only the fields of a shortcut count, never those of its tags or neighbours.
/// An incomplete write is not evidence that the app is absent.
int? findSteamShortcut(
  Uint8List bytes, {
  String name = 'Everyfin',
  String desktopId = 'org.everyfin',
  String image = 'Everyfin.AppImage',
}) {
  const invalid = FormatException('Unreadable Steam shortcuts');
  final data = ByteData.sublistView(bytes);
  var offset = 0;

  int byte() {
    if (offset >= bytes.length) throw invalid;
    return bytes[offset++];
  }

  String text() {
    final end = bytes.indexOf(0, offset);
    if (end < 0) throw invalid;
    final start = offset;
    offset = end + 1;
    return utf8.decode(Uint8List.sublistView(bytes, start, end), allowMalformed: true);
  }

  int? found;
  void readGroup(int depth) {
    if (depth > 16) throw invalid;
    int? id;
    var title = '';
    var program = '';
    for (var type = byte(); type != 8; type = byte()) {
      final key = text().toLowerCase();
      switch (type) {
        case 0:
          readGroup(depth + 1);
        case 1:
          final value = text().toLowerCase();
          if (key == 'appname') title = value;
          if (key == 'exe') program = value.replaceAll('"', '').split('/').last;
        case 2 || 3 || 4 || 6:
          if (offset + 4 > bytes.length) throw invalid;
          if (type == 2 && key == 'appid') id = data.getUint32(offset, Endian.little);
          offset += 4;
        case 7 || 10:
          offset += 8;
        default:
          throw invalid;
      }
    }
    if (depth != 1) return;
    final direct =
        desktopId == 'org.everyfin' &&
        !title.startsWith('everyfin (') &&
        (program == 'everyfin' || RegExp(r'^everyfin(-[0-9.]+)?-x86_64\.appimage$').hasMatch(program));
    if (title == name.toLowerCase() ||
        program == image.toLowerCase() ||
        program == '${desktopId.toLowerCase()}.desktop' ||
        direct) {
      if (id == null || id == 0) throw invalid;
      found ??= id;
    }
  }

  if (byte() != 0 || text().toLowerCase() != 'shortcuts') throw invalid;
  readGroup(0);
  // Some writers also close the outer, unnamed group.
  if (offset < bytes.length && byte() != 8) throw invalid;
  if (offset != bytes.length) throw invalid;
  return found;
}
