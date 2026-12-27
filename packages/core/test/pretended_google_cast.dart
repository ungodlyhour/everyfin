import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';

import '../../cast/test/pretended_device.dart';
import '../../cast/test/pretended_everyfin_page.dart';

const _refusal = CastFailure(CastFailureKind.refused, 'Google says no');

/// Does what Google's code on a phone does, as far as that is documented: it always brings the page along when it gets to a
/// device, comes back by itself after a cut, and says goodbye when it lets go.
class PretendedGoogleCast implements GoogleCast {
  PretendedGoogleCast(this.devices, {required this.page});

  final Map<String, PretendedDevice> devices;

  /// The only one that it leads to.
  final String page;

  /// Whether it is on this phone at all.
  bool isThere = true;

  /// Devices that it does not find.
  final missing = <String>{};
  bool canStart = true;

  /// Whether it brings anything to the page. Google says no to the words then, although the page is there.
  bool canSay = true;
  Duration findTime = const Duration(milliseconds: 300);

  /// What happens right before it gets to a device.
  void Function() beforeStart = () {};

  /// How often anybody has asked anything of it, which wakes it up.
  int calls = 0;
  int starts = 0;
  int quits = 0;
  PretendedSession? session;

  @override
  Stream<List<CastNeighbour>> search() => throw UnimplementedError('The list is not of this package');

  @override
  Future<void> find(CastNeighbour device, {required Duration limit}) async {
    calls++;
    if (!isThere) {
      throw _refusal;
    }

    final isFound = !missing.contains(device.id) && findTime < limit;
    await Future<void>.delayed(isFound ? findTime : limit);
    if (!isFound) {
      throw _refusal;
    }
  }

  @override
  Future<GoogleSession> start(
    CastNeighbour device, {
    required Duration limit,
    required void Function(CastSaying said) onSaid,
    required void Function(CastChange change) onChanged,
  }) async {
    calls++;
    starts++;
    beforeStart();
    session?.leave();
    final there = devices[device.id]!;
    if (!isThere || !canStart || there.isAway) {
      throw _refusal;
    }

    final wasThere = there.pageId == page;
    if (!wasThere) {
      await Future<void>.delayed(there.delay);
      there.show(page);
    }
    return session = PretendedSession(
      there,
      wasThere: wasThere,
      canSay: () => canSay,
      onSaid: onSaid,
      onChanged: onChanged,
    );
  }

  @override
  Future<void> quit() async => quits++;
}

class PretendedSession implements GoogleSession, PretendedGuest {
  PretendedSession(
    this._device, {
    required this.wasThere,
    required bool Function() canSay,
    required void Function(CastSaying said) onSaid,
    required void Function(CastChange change) onChanged,
  }) : _page = _device.page!,
       _canSay = canSay,
       _onSaid = onSaid,
       _onChanged = onChanged {
    _device.guests.add(this);
  }

  static int _guests = 0;

  final PretendedDevice _device;
  final PretendedPage _page;
  final bool Function() _canSay;
  final void Function(CastSaying said) _onSaid;
  final void Function(CastChange change) _onChanged;
  @override
  final String name = 'google-${++_guests}';
  @override
  final bool wasThere;
  bool _isOver = false;
  bool _isCut = false;

  @override
  CastLoudness get volume => (level: _device.level, isMuted: _device.isMuted);

  Future<void> _reach() async {
    await Future<void>.value();
    if (_isOver || _isCut) {
      throw _refusal;
    }
  }

  @override
  Future<void> say(String namespace, Json words) =>
      _reach().then((_) => _canSay() ? _page.hear(name, namespace, _pass(words)) : throw _refusal);

  Json _pass(Json words) => jsonDecode(jsonEncode(words)) as Json;

  @override
  void hear(String namespace, Json words) {
    final said = _pass(words);
    scheduleMicrotask(() => _isOver || _isCut ? null : _onSaid((namespace: namespace, words: said)));
  }

  @override
  Future<void> setVolume(double level) => _reach().then((_) {
    _device
      ..isMuted = _device.staysMuted && _device.isMuted
      ..turn(level);
  });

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
    _close();
    _device.page == _page ? _device.leavePage() : null;
  }

  void _close() {
    _isOver = true;
    _device.guests.remove(this);
  }

  @override
  void leave() {
    if (_isOver) {
      return;
    }

    _close();
    // Our page makes way when the last one has said goodbye and nothing is on.
    if (_device.guests.isEmpty && _device.page == _page && (_page as PretendedEveryfinPage).phase == 'ready') {
      _device.leavePage();
    }
  }

  @override
  void notice() {
    if (_isOver) {
      return;
    }

    if (_device.page != _page) {
      _close();
      return _onChanged(CastChange.cleared);
    }
    _onChanged(CastChange.volume);
  }

  /// Google's code tries by itself to get back to the same page.
  @override
  void hangUp() {
    _isCut = true;
    _device.guests.remove(this);
    _onChanged(CastChange.away);
    unawaited(_comeBack());
  }

  Future<void> _comeBack() async {
    await Future<void>.delayed(castComebackPause);
    if (_isOver) {
      return;
    }

    _isCut = false;
    if (_device.page != _page || _device.isAway) {
      _isOver = true;
      return _onChanged(_device.isAway ? CastChange.lost : CastChange.cleared);
    }
    _device.guests.add(this);
    _onChanged(CastChange.back);
  }
}
