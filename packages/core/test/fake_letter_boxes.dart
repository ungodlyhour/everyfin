import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

/// The boxes of all devices at home, by their addresses, and our meeting point on the web.
class FakeLetterBoxes implements LetterBoxes, ApiSocketConnector {
  final boxes = <Uri, bool Function(Uint8List letter)>{};

  /// Who waits at the meeting point, by the address there.
  final met = <Uri, _FakeLine>{};

  /// Of the device that opens the next one.
  List<String> addresses = const ['192.168.1.5:1'];
  LetterBoxFailed? failure;
  bool hasMeeting = false;

  /// How often whoever waits there asks whether the line is still good.
  Duration? ping;

  /// Hosts that never say anything.
  final silent = <String>{};

  @override
  Future<LetterBox> open(String name, {required bool Function(Uint8List letter) onLetter}) async {
    if (failure case final LetterBoxFailed failure) {
      throw failure;
    }

    final own = [for (final address in addresses) Uri.parse('http://$address/$name')];
    boxes.addAll({for (final address in own) address: onLetter});
    return _FakeLetterBox(own, () => own.forEach(boxes.remove));
  }

  @override
  Future<bool> deliver(Uri address, Uint8List letter) async => switch (met[address]) {
    final _FakeLine line => await line.handOn(letter),
    null when silent.contains(address.host) => await Completer<bool>().future,
    null => boxes[address]?.call(letter) ?? false,
  };

  @override
  Future<ApiSocket> connect(Uri uri, Map<String, String> headers, {Duration? ping}) async {
    this.ping = ping;
    return hasMeeting ? met[uri] = _FakeLine(() => met.remove(uri)) : throw const ServerUnreachable('');
  }
}

/// What our page on the web is told that has sent the address of a server with the [key], and waits for the way on.
Future<List<Map<String, Object?>>> hearAsPage(LetterKey key, {required FakeLetterBoxes boxes}) async {
  final words = <Map<String, Object?>>[];
  final line = await boxes.connect(Uri.parse('$meetingAddress/${key.back.name}'), const {});
  line.messages.cast<Map<String, Object?>>().listen((message) {
    final said = key.back.open(base64Decode(message['letter']! as String));
    words.add(jsonDecode(said!) as Map<String, Object?>);
    line.send({'id': message['id'], 'isRead': true});
  });
  return words;
}

class _FakeLetterBox implements LetterBox {
  _FakeLetterBox(this.addresses, this._close);

  @override
  final List<Uri> addresses;
  final void Function() _close;

  @override
  void close() => _close();
}

class _FakeLine implements ApiSocket {
  _FakeLine(this._onClose);

  final void Function() _onClose;
  final _incoming = StreamController<Object?>();
  final _answers = <String, Completer<bool>>{};

  Future<bool> handOn(Uint8List letter) {
    final id = 'letter ${_answers.length}';
    _incoming.add({'id': id, 'letter': base64.encode(letter)});
    return (_answers[id] = Completer()).future;
  }

  /// Something between the two broke.
  void breakOff() => unawaited(close());

  @override
  Stream<Object?> get messages => _incoming.stream;

  @override
  void send(Object message) {
    final {'id': Object? id, 'isRead': Object? isRead} = message as Map<String, Object?>;
    _answers[id]!.complete(isRead == true);
  }

  @override
  Future<void> close() async {
    _onClose();
    unawaited(_incoming.close());
  }
}
