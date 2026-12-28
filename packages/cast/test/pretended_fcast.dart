import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cast/fcast.dart';
import 'package:cast/src/flat.dart';

class PretendedFCast implements FCastChannel {
  PretendedFCast({this.version = 3, this.fingerprint, this.formats, this.playing, this.answers = true});

  final int version;
  final String? fingerprint;
  final Flat? formats;
  final Json? playing;
  bool answers;
  bool secured = false;
  bool cutOff = false;
  final sent = <Uint8List>[];
  final _input = StreamController<Uint8List>();

  List<int> get codes => [for (final packet in sent) packet[4]];
  Json words(int code) => jsonDecode(utf8.decode(sent.lastWhere((packet) => packet[4] == code).sublist(5))) as Json;

  @override
  Stream<Uint8List> get incoming => _input.stream;

  @override
  void add(Uint8List bytes) {
    sent.add(bytes);
    if (ByteData.sublistView(bytes).getUint32(0, Endian.little) != bytes.length - 4) {
      throw StateError('Wrong length');
    }
    if (!answers) {
      return;
    }
    switch (bytes[4]) {
      case 11:
        if (version > 1) {
          say(11, {'version': version});
        }
      case 14:
        say(14, {'playData': playing});
      case 20:
        if (!secured) {
          throw StateError('Sent before TLS');
        }
        if (FlatReader(Uint8List.sublistView(bytes, 5)).byte(0) == 6) {
          flat(7, [
            Flat(['TV']),
            if (formats != null) Flat([formats]),
          ]);
        }
      case 12:
        say(13);
    }
  }

  void send(List<int> data) => _input.add(Uint8List.fromList(data));
  void say(int code, [Json? value]) => _deliver(code, value == null ? [] : utf8.encode(jsonEncode(value)));
  void flat(int kind, List<Object?> fields) => _deliver(20, Flat([kind, Flat(fields)]).write());
  void _deliver(int code, List<int> data) {
    final length = data.length + 1;
    send([length & 255, (length >> 8) & 255, length >> 16, 0, code, ...data]);
  }

  @override
  Future<void> secure(String fingerprint) async {
    if (this.fingerprint != fingerprint) {
      throw const FormatException('Different key');
    }
    secured = true;
  }

  @override
  void cut() => cutOff = true;

  void hangUp() => _input.close();
}
