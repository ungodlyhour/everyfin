import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../observable.dart';
import '../ports.dart';
import 'device_request.dart';
import 'entry.dart';
import 'entry_code.dart';
import 'letter_key.dart';

/// Shows a code while this device is on no server, and waits until a phone that has read it says where the server is and who may
/// be in. A phone at home comes to it directly. For any other it waits at our meeting point too, which cannot read what the
/// phone says.
class EntryWait {
  EntryWait({
    required String deviceId,
    required String device,
    required LetterBoxes? boxes,
    required ApiSocketConnector meeting,
    required Logger logger,
    required void Function(EntryWord word, LetterKey key) onAnswer,
  }) : _deviceId = deviceId,
       _device = device,
       _boxes = boxes,
       _meeting = meeting,
       _logger = logger,
       _onAnswer = onAnswer;

  final String _deviceId;
  final String _device;

  /// Null where nothing at home is to come to this device by itself.
  final LetterBoxes? _boxes;
  final ApiSocketConnector _meeting;
  final Logger _logger;

  /// Gets an [EntryAnswer] or an [EntryAddress], and the key it came with.
  final void Function(EntryWord word, LetterKey key) _onAnswer;

  /// Null while no phone could reach this device.
  final code = Observable<EntryCode?>(null);
  LetterBox? _box;
  ApiSocket? _line;
  Timer? _openAgain;
  Timer? _meetAgain;
  Timer? _proof;
  int _run = 0;

  /// Begins with a new key each time, and goes on until [stop] where one of the two ways is closed: a network can come later.
  /// Returns false when both are closed for now.
  Future<bool> start() async {
    stop();
    final run = _run;
    final key = LetterKey.random();
    final ways = await Future.wait([_open(key, run), _meet(key, run)]);
    return ways.contains(true) || run != _run;
  }

  /// Returns whether a phone at home can come to this device.
  Future<bool> _open(LetterKey key, int run) async {
    if (_boxes == null) {
      return false;
    }

    LetterBox? box;
    try {
      box = await _boxes.open(key.name, onLetter: (letter) => _read(key, letter, run));
    } on LetterBoxFailed catch (error) {
      _logger.debug('$error');
    }
    final isOpen = run == _run && box != null && box.addresses.isNotEmpty;
    if (isOpen) {
      _box = box;
      _show(key);
    } else {
      box?.close();
      if (run == _run) {
        _openAgain = Timer(waitAgainDelay, () => unawaited(_open(key, run)));
      }
    }
    return isOpen;
  }

  /// Returns whether the meeting point is there. Goes back to it when the line breaks.
  Future<bool> _meet(LetterKey key, int run) async {
    var isProven = false;
    void comeAgain() {
      if (run == _run) {
        _proof?.cancel();
        // A line that was good for a while is missed at once, because the code is still on the screen.
        _meetAgain = Timer(isProven ? Duration.zero : waitAgainDelay, () => unawaited(_meet(key, run)));
      }
    }

    final ApiSocket line;
    try {
      line = await _meeting.connect(Uri.parse('$meetingAddress/${key.name}'), const {}, ping: meetingPing);
    } on ApiException catch (error) {
      _logger.debug('Nobody to meet: $error');
      comeAgain();
      return false;
    }

    if (run != _run) {
      unawaited(line.close());
      return false;
    }

    _line = line;
    _proof = Timer(waitAgainDelay, () => isProven = true);
    line.messages.listen(
      (message) => switch (message) {
        {'id': final Object id, 'letter': final String letter} => line.send({
          'id': id,
          'isRead': _read(key, _decode(letter), run),
        }),
        _ => null,
      },
      onError: (_) {},
      onDone: comeAgain,
    );
    if (code.value == null) {
      _show(key);
    }
    return true;
  }

  void _show(LetterKey key) => code.value = EntryCode(
    key: key,
    deviceId: _deviceId,
    device: _device,
    addresses: [for (final address in _box?.addresses ?? const <Uri>[]) address.authority],
  );

  static Uint8List _decode(String letter) {
    try {
      return base64.decode(letter);
    } on FormatException {
      return Uint8List(0);
    }
  }

  void stop() {
    _run++;
    _openAgain?.cancel();
    _meetAgain?.cancel();
    _proof?.cancel();
    _box?.close();
    unawaited(_line?.close());
    _box = null;
    _line = null;
    code.value = null;
  }

  bool _read(LetterKey key, Uint8List letter, int run) {
    final word = run == _run ? EntryWord.tryParse(key.open(letter) ?? '') : null;
    if (word is! EntryAnswer && word is! EntryAddress) {
      return false;
    }

    // A phone comes to all addresses of this device at once, and its letter counts once.
    _run++;
    // It hears first that it has arrived.
    Timer.run(() {
      stop();
      _onAnswer(word!, key);
    });
    return true;
  }
}

/// Takes the [answer] to the device with the [code] where that is at home, as this phone is. Returns whether it has it now.
Future<bool> sendHome(EntryCode code, EntryAnswer answer, {required LetterBoxes boxes}) =>
    _deliver(code, answer, boxes, limit: letterLimitAtHome);

/// The same by way of our meeting point too, wherever the device is. Anybody can print a code or send it to somebody. So this
/// is only for whoever has said that they have the device in front of them.
Future<bool> sendAnywhere(EntryCode code, EntryAnswer answer, {required LetterBoxes boxes}) =>
    _deliver(code, answer, boxes, limit: letterLimit, others: const [meetingAddress]);

/// Our page on the web that has sent an [EntryAddress], and waits at the meeting point for what this device says to it.
class EntryPage {
  /// With the key that the address came with.
  EntryPage(LetterKey key, {required LetterBoxes boxes}) : _key = key.back, _boxes = boxes;

  final LetterKey _key;
  final LetterBoxes _boxes;
  Timer? _again;
  int _run = 0;

  /// Leads it on to where the server lets this device in, so that nobody scans a second code.
  void leadOn(DeviceRequest request) => _tell({'link': '${request.getAddress()}'});

  /// No server was at the address. The page can send another one with the key of the code that is on the screen now.
  void askAgain(LetterKey next) => _tell({'key': '$next'});

  void stop() {
    _run++;
    _again?.cancel();
  }

  void _tell(Map<String, String> word) {
    stop();
    unawaited(_deliver(_key.seal(jsonEncode(word)), _run, tries: pageTries));
  }

  Future<void> _deliver(Uint8List letter, int run, {required int tries}) async {
    final isHeard = await _boxes
        .deliver(Uri.parse('$meetingAddress/${_key.name}'), letter)
        .timeout(letterLimit, onTimeout: () => false);
    if (!isHeard && run == _run && tries > 1) {
      _again = Timer(pageAgainDelay, () => unawaited(_deliver(letter, run, tries: tries - 1)));
    }
  }
}

/// A device that has it closes both ways, so it is never told twice.
Future<bool> _deliver(
  EntryCode code,
  EntryAnswer answer,
  LetterBoxes boxes, {
  required Duration limit,
  List<String> others = const [],
}) {
  final letter = code.key.seal(answer.toText());
  return Stream.fromFutures([
    for (final place in [...code.addresses.map((address) => 'http://$address'), ...others])
      boxes.deliver(Uri.parse('$place/${code.key.name}'), letter).timeout(limit, onTimeout: () => false),
  ]).contains(true);
}
