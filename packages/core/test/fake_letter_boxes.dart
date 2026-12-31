import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

/// The boxes of all devices at home, by their addresses, and our meeting point on the web.
class FakeLetterBoxes implements LetterBoxes, ApiSocketConnector {
  final boxes = <Uri, LetterReader>{};

  /// Who waits at the meeting point, by the address there.
  final met = <Uri, _FakeLine>{};

  /// Of the device that opens the next one.
  List<String> addresses = const ['192.168.1.5:1'];
  LetterBoxFailed? failure;
  bool hasMeeting = false;

  /// How many letters went by way of the meeting point.
  int handedOn = 0;

  /// How often whoever waits there asks whether the line is still good.
  Duration? ping;

  /// Hosts that never say anything.
  final silent = <String>{};

  @override
  Future<LetterBox> open(String name, {required LetterReader onLetter}) async {
    if (failure case final LetterBoxFailed failure) {
      throw failure;
    }

    final own = [for (final address in addresses) Uri.parse('http://$address/$name')];
    boxes.addAll({for (final address in own) address: onLetter});
    return _FakeLetterBox(own, () => own.forEach(boxes.remove));
  }

  @override
  Future<Uint8List?> deliver(Uri address, Uint8List letter) async => switch (met[address]) {
    final _FakeLine line => await _handOn(line, letter),
    null when silent.contains(address.host) => await Completer<Uint8List?>().future,
    null => boxes[address]?.call(letter),
  };

  Future<Uint8List?> _handOn(_FakeLine line, Uint8List letter) {
    handedOn++;
    return line.handOn(letter);
  }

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
  final _answers = <String, Completer<Uint8List?>>{};

  Future<Uint8List?> handOn(Uint8List letter) {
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
    final letter = message['letter'] as String? ?? '';
    _answers[id]!.complete(isRead == true ? base64Decode(letter) : null);
  }

  @override
  Future<void> close() async {
    _onClose();
    unawaited(_incoming.close());
  }
}

/// A phone that has read the [code], after somebody has seen the same number on both. Returns its visit.
Future<EntryVisit> visit(EntryCode code, {required FakeLetterBoxes boxes}) async {
  final visit = (await EntryVisit.begin(code, boxes: boxes))!;
  await visit.tell(const EntryMatch(isSame: true));
  return visit;
}

/// What our page on the web says with the key of the [code], and hears.
Future<EntryWord?> sayAsPage(LetterKey key, EntryWord word, {required FakeLetterBoxes boxes, String? place}) async {
  final address = Uri.parse('$meetingAddress/${place ?? key.name}');
  final answer = await boxes.deliver(address, key.seal(word.toText()));
  return answer == null || answer.isEmpty ? null : EntryWord.tryParse(key.back.open(answer)!);
}

/// Our page on the web after somebody has seen the same number there and on the device with the [code]. Returns their key.
Future<LetterKey> meetAsPage(LetterKey code, {required FakeLetterBoxes boxes}) async {
  final half = LetterKey.draw();
  final answer = await sayAsPage(code, EntryPromise(EntryPair.promise(code, half)), boxes: boxes);
  await sayAsPage(code, EntryHalf(half), boxes: boxes);
  return EntryPair(code, ofPhone: half, ofDevice: (answer! as EntryHalf).half).key;
}
