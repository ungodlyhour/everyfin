import 'dart:async';

import 'package:cast/cast.dart';

import '../constants.dart';
import '../ports.dart';
import 'cast_carrier.dart';

/// A Chromecast at the end of our own line, for as long as it is used from here. Here is all that is only so with that:
/// whether the device is real, that the line is cut now and then and made again, and what can go wrong with it.
class CastStage implements CastCarrier {
  /// [open] makes a line, and [check] looks at what the device shows of itself. When that proves nothing, [mayTrust] asks
  /// the person whether they want the device all the same. It is null when they do.
  CastStage({
    required Future<CastLine> Function() open,
    required ProofFinding Function(DeviceProof proof) check,
    required Future<bool> Function()? mayTrust,
    required Duration Function() steady,
    required Logger logger,
  }) : _open = open,
       _check = check,
       _mayTrust = mayTrust,
       _isTrusted = mayTrust == null,
       _steady = steady,
       _logger = logger;

  static const _gone = CastRefused('The page is gone');

  final Future<CastLine> Function() _open;
  final ProofFinding Function(DeviceProof proof) _check;
  final Duration Function() _steady;
  final Logger _logger;

  /// Asks once, and not out of the blue when a line comes back.
  Future<bool> Function()? _mayTrust;
  bool _isTrusted;

  void Function(CastSaying said)? _onSaid;
  void Function(CastChange change)? _onChanged;

  /// Of our page.
  late String _id;

  /// Not there yet while the line is made.
  Future<CastDevice>? _device;
  CastPage? _page;

  /// Fails when our page goes, as nobody answers for it after that.
  var _going = Completer<Never>()..future.ignore();
  Future<void>? _launching;

  /// Whether to ask for our page again when the device refuses it.
  bool _isWanted = false;
  bool _isLeft = false;

  /// Completes when the line is wanted again. Null while it is.
  Completer<void>? _rest;

  /// Our page goes because we want it to.
  bool _isEnding = false;

  /// Until the next line may be made. A device that hangs up each time would otherwise be asked without a break.
  Future<void> _pause = Future.value();

  /// Whether our page was there before us.
  bool _isFound = false;

  @override
  CastLoudness? volume;

  @override
  bool get hasPage => _page != null;

  @override
  void follow({required void Function(CastSaying said) onSaid, required void Function(CastChange change) onChanged}) {
    _onSaid = onSaid;
    _onChanged = onChanged;
  }

  /// Does [work] on the device as soon as there is a line to it.
  Future<T> _with<T>(Future<T> Function(CastDevice device) work) async {
    try {
      return await work(await (_device ??= _connect()));
    } on CastException catch (error) {
      throw CastFailure(switch (error) {
        CastRefused() => CastFailureKind.refused,
        CastUnanswered() => CastFailureKind.unanswered,
        CastUnreachable() || CastLineOver() => CastFailureKind.unreachable,
      }, '$error');
    }
  }

  @override
  Future<CastLook> look() => _with((device) async {
    final CastStatus(:pages, :isActiveInput, :isStandby) = await device.getStatus();
    final page = pages?.where((page) => !page.isIdleScreen).firstOrNull;
    return (
      shown: page == null ? null : (id: page.id, name: page.name),
      isFree: page == null && (pages?.isNotEmpty ?? false) && isActiveInput && !isStandby,
    );
  });

  @override
  Future<bool> knows(String page) => _with((device) => device.knows(page));

  /// Nobody has vouched for the device yet, and a line that is cut stays so.
  @override
  Future<void> open(String page) {
    _id = page;
    return _with((_) async {});
  }

  @override
  Future<void> vouch() => _with((device) async {
    await _findOut(device);
    _watch(device.line);
  });

  /// Throws when [device] may not be told anything.
  Future<void> _findOut(CastDevice device) async {
    final ask = _mayTrust;
    _mayTrust = null;
    final doubt = _isTrusted ? null : await _findDoubt(device);
    if (doubt == null) {
      return;
    }

    _logger.debug('A Chromecast does not show that it is real: $doubt');
    final answer = await Future.any<bool?>([ask?.call() ?? Future.value(false), device.line.ended.then((_) => null)]);
    if (answer == null) {
      throw CastLineOver(await device.line.ended);
    }

    _isTrusted = answer;
    if (!answer) {
      throw CastFailure(CastFailureKind.declined, doubt);
    }
  }

  /// Null when the device is one of Google's makers. Theirs stay real when their certificates have run out.
  Future<String?> _findDoubt(CastDevice device) async {
    try {
      final finding = _check(await device.askForProof());
      return finding == ProofFinding.genuine || finding == ProofFinding.outdated ? null : finding.name;
    } on CastRefused catch (error) {
      return '$error';
    }
  }

  @override
  Future<bool> join() => _with(_join);

  Future<bool> _join(CastDevice device) async {
    _page = await device.join(_id);
    return _isFound = hasPage;
  }

  @override
  Future<bool> launch({required Duration patience}) async {
    if (_page == null) {
      _isWanted = true;
      await (_launching ??= _with((device) => _launch(device, patience)).whenComplete(() => _launching = null));
    }
    return _isFound;
  }

  @override
  void callOff() => _isWanted = false;

  /// One that is there already may have the film of somebody else on.
  Future<void> _launch(CastDevice device, Duration patience) async {
    final since = _steady();
    while (true) {
      try {
        if (!await _join(device)) {
          _page = await device.launch(_id);
        }
        return;
      } on CastRefused catch (error) {
        // It does that for a moment after the end of the last one.
        _logger.debug('The Chromecast does not begin with the page: $error');
        if (_steady() - since >= patience) {
          rethrow;
        }
        await Future<void>.delayed(castLaunchInterval);
        if (!_isWanted) {
          rethrow;
        }
      }
    }
  }

  /// That takes a real one a tenth of a second.
  @override
  Future<void> end() => _with((device) async {
    final page = _findPage();
    _isEnding = true;
    try {
      await device.stop(page).timeout(castStopLimit, onTimeout: () => throw const CastUnanswered('STOP'));
    } on CastRefused catch (error) {
      _logger.debug('The page on the Chromecast was gone already: $error');
    } finally {
      _isEnding = false;
    }
    _page == page ? _forget() : null;
  });

  @override
  Future<void> tell(String namespace, Json words) =>
      _with((device) async => device.line.say(namespace, to: _findPage().address, words: words));

  @override
  Future<Json> askPlayer(Json question, {Duration limit = answerLimit}) => _with((device) {
    final answer = device.line.ask(mediaNamespace, to: _findPage().address, question: question, limit: limit);
    return Future.any([answer, _going.future]);
  });

  CastPage _findPage() => _page ?? (throw _gone);

  @override
  Future<void> setVolume(double level) => _with((device) async {
    final status = await device.setVolume(level);
    if (level > 0 && (status.volume?.isMuted ?? false)) {
      await device.setMuted(isMuted: false);
    }
  });

  @override
  Future<void> setMuted({required bool isMuted}) => _with((device) => device.setMuted(isMuted: isMuted));

  @override
  Future<void> clear() => _clear().timeout(castStopLimit, onTimeout: () {});

  Future<void> _clear() async {
    callOff();
    try {
      // One that is on its way would come when nobody is there to end it.
      await _launching;
      if (_page case final CastPage page) {
        final device = await _device!.timeout(answerLimit);
        await device.stop(page);
      }
    } on Exception catch (error) {
      _logger.debug('Could not end the page on the Chromecast: $error');
    }
    leave();
  }

  /// The line is cut until somebody is back. What is asked of the device meanwhile waits for that.
  @override
  set isWatched(bool isWatched) => isWatched ? _wake() : _doze();

  void _doze() {
    _rest ??= Completer();
    _device?.then((device) => _rest == null ? null : device.line.cut()).ignore();
  }

  void _wake() {
    _rest?.complete();
    _rest = null;
  }

  @override
  void leave() {
    _isLeft = true;
    _wake();
    _device?.then((device) => device.line.cut()).ignore();
  }

  Future<CastDevice> _connect() async {
    _pause = Future.delayed(castComebackPause);
    final line = await _open();
    line.heard.listen(_hear);
    return CastDevice(line);
  }

  void _watch(CastLine line) => unawaited(line.ended.then((end) => _isLeft ? null : _onCut(end)));

  void _onCut(LineEnd end) {
    _logger.debug('The line to the Chromecast is ${end.name}');
    // Whoever asks for something meanwhile hears of it when that fails.
    _device = _comeBack(isQuiet: _rest != null)..ignore();
    _onChanged?.call(CastChange.away);
  }

  /// When it [isQuiet] nobody was here to see the line go. They only have to hear of that when it does not come back at once.
  Future<CastDevice> _comeBack({required bool isQuiet}) async {
    for (var tries = 1; ; tries++) {
      await _pause;
      await _rest?.future;
      if (_isLeft) {
        throw const CastLineOver(LineEnd.left);
      }

      try {
        return await _greetAgain(await _connect());
      } on Exception catch (error) {
        if (_isLeft) {
          rethrow;
        }

        _logger.debug('The Chromecast does not come back: $error');
        if (tries == castComebackTries) {
          _onChanged?.call(CastChange.lost);
          rethrow;
        }

        isQuiet && tries == 1 ? _onChanged?.call(CastChange.away) : null;
      }
    }
  }

  Future<CastDevice> _greetAgain(CastDevice device) async {
    try {
      // Another one may have its address by now.
      await _findOut(device);
      if (_page case final CastPage page when (await device.join(_id))?.session != page.session) {
        _onCleared();
      }
    } on Exception {
      device.line.cut();
      rethrow;
    }
    if (!_isLeft) {
      _watch(device.line);
      _onChanged?.call(CastChange.back);
    }
    return device;
  }

  void _hear(CastMessage message) {
    if (_isLeft) {
      return;
    }

    final page = _page;
    if (page != null && message.source == page.address) {
      return message.namespace == connectionNamespace
          ? _onCleared()
          : _onSaid?.call((namespace: message.namespace, words: message.words));
    }

    if (CastStatus.read(message) case final CastStatus status) {
      if (status.volume case CastVolume(:final level, :final isMuted)) {
        volume = (level: level, isMuted: isMuted);
      }
      _onChanged?.call(CastChange.volume);
      if (page != null && (status.pages?.every((other) => other.session != page.session) ?? false)) {
        _onCleared();
      }
    }
  }

  void _onCleared() {
    if (!_isEnding) {
      _forget();
      _onChanged?.call(CastChange.cleared);
    }
  }

  void _forget() {
    _page = null;
    _going.completeError(_gone);
    _going = Completer()..future.ignore();
  }
}
