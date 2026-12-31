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
import 'entry_pair.dart';
import 'letter_key.dart';

/// Shows a code while this device is on no server, and waits until a phone that has read it says where the server is and who may
/// be in. Before that both show a number, and somebody has to say on the phone that it is the same, see [EntryPair]. A phone at
/// home comes to it directly. For any other it waits at our meeting point too, which cannot read what the phone says.
class EntryWait {
  EntryWait({
    required String deviceId,
    required String device,
    required LetterBoxes? boxes,
    required ApiSocketConnector meeting,
    required Logger logger,
    required DateTime Function() now,
    required void Function(EntryWord word, LetterKey key) onAnswer,
    required void Function() onOutdated,
  }) : _deviceId = deviceId,
       _device = device,
       _boxes = boxes,
       _meeting = meeting,
       _logger = logger,
       _now = now,
       _onAnswer = onAnswer,
       _onOutdated = onOutdated;

  final String _deviceId;
  final String _device;

  /// Null where nothing at home is to come to this device by itself.
  final LetterBoxes? _boxes;
  final ApiSocketConnector _meeting;
  final Logger _logger;

  /// Goes on evenly, also while the device sleeps.
  final DateTime Function() _now;

  /// Gets an [EntryAnswer] or an [EntryAddress], and the key that this device shares with whoever has said it.
  final void Function(EntryWord word, LetterKey key) _onAnswer;

  /// For a phone with a version that shows no number. It is told nothing, and believes that nobody is here.
  final void Function() _onOutdated;

  /// Null while no phone could reach this device.
  final code = Observable<EntryCode?>(null);

  /// False once it is clear that no phone can reach this device for now.
  final hasWay = Observable(true);

  /// What to compare with the phone that came last. Null while there is none. The code stays good for another one.
  final visitor = Observable<EntryVisitor?>(null);
  LetterBox? _box;
  ApiSocket? _line;
  Timer? _openAgain;
  Timer? _meetAgain;
  Timer? _proof;
  Timer? _parting;
  int _run = 0;

  /// The phone that has begun last, and how many have.
  ({String promise, Uint8List half})? _greeting;
  int _greetings = 0;

  /// Shared with the phone whose number is shown.
  LetterKey? _friend;

  /// When the last number came. What was agreed with it ends [pairLimit] later, however often the phone tries again.
  late DateTime _pairedAt;

  /// Begins with a new key each time, and goes on until [stop] where one of the two ways is closed: a network can come later.
  /// The [friend] is the key of somebody who has compared the numbers before, and can try again without that for what is left of
  /// their time.
  Future<void> start({LetterKey? friend}) async {
    stop();
    if (friend != null) {
      final left = pairLimit - _now().difference(_pairedAt);
      if (left > Duration.zero) {
        _friend = friend;
        _parting = Timer(left, _beginAgain);
      }
    }
    final run = _run;
    final key = LetterKey.random();
    final ways = await Future.wait([_open(key, run), _meet(key, run)]);
    if (run == _run) {
      hasWay.value = ways.contains(true);
    }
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
        {'id': final Object id, 'letter': final String letter} => line.send(
          _answer(id, _read(key, _decode(letter), run)),
        ),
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

  static Map<String, Object> _answer(Object id, Uint8List? answer) => {
    'id': id,
    'isRead': answer != null,
    if (answer != null && answer.isNotEmpty) 'letter': base64.encode(answer),
  };

  void _show(LetterKey key) {
    hasWay.value = true;
    code.value = EntryCode(
      key: key,
      deviceId: _deviceId,
      device: _device,
      addresses: [for (final address in _box?.addresses ?? const <Uri>[]) address.authority],
    );
  }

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
    _parting?.cancel();
    _box?.close();
    unawaited(_line?.close());
    _box = null;
    _line = null;
    _greeting = null;
    _greetings = 0;
    _friend = null;
    visitor.value = null;
    code.value = null;
  }

  Uint8List? _read(LetterKey key, Uint8List letter, int run) {
    if (run != _run) {
      return null;
    }

    final said = _friend?.open(letter);
    if (said != null) {
      return _hear(_friend!, EntryWord.tryParse(said));
    }

    return switch (EntryWord.tryParse(key.open(letter) ?? '')) {
      EntryPromise(:final promise) => _greet(key, promise),
      EntryHalf(:final half) => _meetHalf(key, half),
      EntryAnswer() || EntryAddress() => _refuse(),
      _ => null,
    };
  }

  static final _nothing = Uint8List(0);

  Uint8List? _refuse() {
    _onOutdated();
    return null;
  }

  Uint8List? _greet(LetterKey key, String promise) {
    // It comes to all addresses of this device at once.
    if (promise != _greeting?.promise) {
      _greetings++;
      if (_greetings > mostGreetings) {
        _beginAgain();
        return null;
      }

      _greeting = (promise: promise, half: LetterKey.draw());
    }
    return key.back.seal(EntryHalf(_greeting!.half).toText());
  }

  Uint8List? _meetHalf(LetterKey key, Uint8List half) {
    final greeting = _greeting;
    if (greeting == null || EntryPair.promise(key, half) != greeting.promise) {
      return null;
    }

    final pair = EntryPair(key, ofPhone: half, ofDevice: greeting.half);
    if (pair.key.name != _friend?.name) {
      _friend = pair.key;
      visitor.value = (number: pair.number, isSure: false);
      _pairedAt = _now();
      _parting?.cancel();
      _parting = Timer(pairLimit, _beginAgain);
    }
    return _nothing;
  }

  Uint8List? _hear(LetterKey friend, EntryWord? word) {
    switch (word) {
      case EntryMatch(:final isSame):
        if (visitor.value case (:final number, isSure: _)) {
          isSame ? visitor.value = (number: number, isSure: true) : _beginAgain();
        }
      case EntryAnswer() || EntryAddress():
        // A phone comes to all addresses of this device at once, and its letter counts once.
        _run++;
        // It hears first that it has arrived.
        Timer.run(() {
          stop();
          _onAnswer(word!, friend);
        });
      case _:
        return null;
    }
    return _nothing;
  }

  /// With another code. Whoever is there now still gets an answer.
  void _beginAgain() {
    final run = ++_run;
    Timer.run(() {
      if (run == _run) {
        unawaited(start());
      }
    });
  }
}

/// The number to compare, and whether somebody has said on the phone that it is the same.
typedef EntryVisitor = ({String number, bool isSure});

/// Our page on the web that has sent an [EntryAddress], and waits at the meeting point for what this device says to it.
class EntryPage {
  /// With the key that this device shares with it.
  EntryPage(LetterKey key, {required LetterBoxes boxes}) : _key = key.back, _boxes = boxes;

  final LetterKey _key;
  final LetterBoxes _boxes;
  Timer? _again;
  int _run = 0;

  /// Leads it on to where the server lets this device in, so that nobody scans a second code.
  void leadOn(DeviceRequest request) => _tell({'link': '${request.getAddress()}'});

  /// No server was at the address. The page finds this device under the code that is on the screen now, and needs no new number.
  /// It does not get the key in that code: only whoever sees the screen may begin with one.
  void askAgain(LetterKey next) => _tell({'place': next.name});

  void stop() {
    _run++;
    _again?.cancel();
  }

  void _tell(Map<String, String> word) {
    stop();
    unawaited(_deliver(_key.seal(jsonEncode(word)), _run, tries: pageTries));
  }

  Future<void> _deliver(Uint8List letter, int run, {required int tries}) async {
    final answer = await _boxes
        .deliver(Uri.parse('$meetingAddress/${_key.name}'), letter)
        .timeout(letterLimit, onTimeout: () => null);
    if (answer == null && run == _run && tries > 1) {
      _again = Timer(pageAgainDelay, () => unawaited(_deliver(letter, run, tries: tries - 1)));
    }
  }
}
