import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';

import '../../cast/test/pretended_device.dart';

/// Leads to a device without any line, as the code of somebody else would. It keeps what [CastCarrier] promises, and
/// nothing beyond that can be told from it.
class PretendedCarrier implements CastCarrier, PretendedGuest {
  PretendedCarrier(this._device);

  static const _gone = CastFailure(CastFailureKind.refused, 'The page is gone');
  static int _guests = 0;

  final PretendedDevice _device;
  @override
  final String name = 'guest-${++_guests}';
  late void Function(CastSaying said) _onSaid;
  late void Function(CastChange change) _onChanged;
  late String _id;
  PretendedPage? _page;
  bool _isFound = false;
  final _questions = <Object, Completer<Json>>{};
  int _asked = 0;

  /// Completes when something gets there again. Null while it does.
  Completer<void>? _absence;
  bool _isWatched = true;
  bool _isLeft = false;

  @override
  void follow({required void Function(CastSaying said) onSaid, required void Function(CastChange change) onChanged}) {
    _onSaid = onSaid;
    _onChanged = onChanged;
  }

  /// Nobody gets there at once.
  Future<void> _reach() async {
    await Future<void>.value();
    await _absence?.future;
    if (_device.isAway || _isLeft) {
      throw const CastFailure(CastFailureKind.unreachable, 'Nobody is there');
    }
    _device.guests.add(this);
  }

  @override
  Future<CastLook> look() => _reach().then(
    (_) => switch (_device.pageId) {
      null => (shown: null, isFree: _device.isActiveInput && !_device.isStandby),
      final id => (shown: (id: id, name: _device.page!.name), isFree: false),
    },
  );

  @override
  Future<bool> knows(String page) => _reach().then((_) => _device.pages.containsKey(page));

  @override
  Future<void> open(String page) {
    _id = page;
    return _reach();
  }

  @override
  Future<void> vouch() => _reach();

  @override
  Future<bool> join() async {
    await _reach();
    _page = _device.pageId == _id ? _device.page : null;
    return _isFound = hasPage;
  }

  @override
  Future<bool> launch({required Duration patience}) async {
    if (!hasPage && !await join()) {
      await Future<void>.delayed(_device.delay);
      _device.show(_id);
      _page = _device.page;
    }
    return _isFound;
  }

  @override
  void callOff() {}

  @override
  bool get hasPage => _page != null;

  @override
  Future<void> tell(String namespace, Json words) async {
    await _reach();
    (_page ?? (throw _gone)).hear(name, namespace, _pass(words));
  }

  @override
  Future<Json> askPlayer(Json question, {Duration limit = answerLimit}) async {
    final number = ++_asked;
    final answer = _questions[number] = Completer<Json>();
    try {
      await tell(mediaNamespace, {...question, 'requestId': number});
      return await answer.future.timeout(
        limit,
        onTimeout: () => throw const CastFailure(CastFailureKind.unanswered, 'It says nothing'),
      );
    } finally {
      _questions.remove(number);
    }
  }

  /// As it is when it has gone from one program to another.
  Json _pass(Json words) => jsonDecode(jsonEncode(words)) as Json;

  @override
  void hear(String namespace, Json words) => scheduleMicrotask(() {
    if (!_isLeft && _absence == null) {
      final said = _pass(words);
      _onSaid((namespace: namespace, words: said));
      _questions[said['requestId']]?.complete(said);
    }
  });

  @override
  CastLoudness get volume => (level: _device.level, isMuted: _device.isMuted);

  @override
  Future<void> setVolume(double level) => _reach().then((_) => _device.turn(level));

  @override
  Future<void> setMuted({required bool isMuted}) => _reach().then(
    (_) => _device
      ..isMuted = isMuted
      ..turn(_device.level),
  );

  @override
  Future<void> end() async {
    await _reach();
    await Future<void>.delayed(_device.endTime);
    if (hasPage) {
      _forgetPage();
      _device.leavePage();
    }
  }

  void _forgetPage() {
    _page = null;
    for (final question in _questions.values) {
      question.completeError(_gone);
    }
    _questions.clear();
  }

  @override
  Future<void> clear() => end().whenComplete(leave);

  @override
  void leave() {
    _isLeft = true;
    _device.guests.remove(this);
    _absence?.complete();
    _absence = null;
  }

  @override
  void notice() {
    if (hasPage && _device.page != _page) {
      _forgetPage();
      _onChanged(CastChange.cleared);
    }
    _onChanged(CastChange.volume);
  }

  @override
  set isWatched(bool isWatched) {
    _isWatched = isWatched;
    isWatched ? unawaited(_comeBack()) : hangUp();
  }

  @override
  void hangUp() {
    _device.guests.remove(this);
    _absence ??= Completer();
    _onChanged(CastChange.away);
    unawaited(_comeBack());
  }

  Future<void> _comeBack() async {
    await Future<void>.delayed(castComebackPause);
    if (_absence case final Completer<void> absence when _isWatched && !_isLeft) {
      _absence = null;
      _device.guests.add(this);
      notice();
      _onChanged(CastChange.back);
      absence.complete();
    }
  }
}
