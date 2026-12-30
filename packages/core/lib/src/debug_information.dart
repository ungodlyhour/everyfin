part of 'report.dart';

/// A temporary report for the server of the person on this screen. Nothing runs until the plugin knows the feature.
class DebugInformation {
  DebugInformation({
    required this.plugin,
    required this.client,
    required this.journal,
    required this.store,
    required this.accountId,
    required this.isHere,
    required this.player,
    required this.app,
    required this.device,
    required this.capabilities,
    required this.isClockWrong,
  });

  final ServerPlugin plugin;
  final JellyfinClient client;
  final Journal journal;
  final KeyValueStore store;
  final String accountId;
  final bool Function() isHere;
  final QueuePlayer? Function() player;
  final String app;
  final String device;
  final PlaybackCapabilities Function() capabilities;
  final bool Function() isClockWrong;

  /// In local time. Null while nothing is shared from this device.
  final until = Observable<DateTime?>(null);
  void Function()? _stopListening;
  Timer? _end;
  Timer? _send;
  Timer? _sample;
  DateTime? _deadline;
  String? _period;
  String? _declined;
  String? _refused;
  String? _server;
  String? _stream;
  int _number = 0;
  int _cursor = 0;
  String? _pending;
  bool _busy = false;
  bool _urgent = false;
  bool _looking = false;
  void Function()? _stopWatching;
  int _privacyChanges = 0;
  ({LiveView view, LocalSample? sample, int? dropped})? _previous;

  String get _key => 'debug-off/$accountId';
  bool get _here => _stopListening != null && isHere();
  bool get _active => _here && (_end?.isActive ?? false) && _deadline!.isAfter(plugin.steadyNow());

  bool get _private => player()?.isUnnoted.value == true;

  void start() {
    // Filter at the time of writing, even before an administrator starts collecting.
    journal._isPrivate = () => _private;
    _stopListening ??= plugin.current.listen(_offer);
    _offer(plugin.current.value);
  }

  void close() {
    if (_stopListening == null) return;
    _stopListening!();
    _stopListening = null;
    _finish();
    journal._isPrivate = () => true;
  }

  void _offer(PluginAnswer? answer) {
    if (!_here) return;
    final values = answer?.offer(PluginFeature.debug)?.values;
    final period = values?['period'];
    final remaining = values?['remainingMs'];
    final end = switch (values?['until']) {
      final String time => DateTime.tryParse(time)?.toLocal(),
      _ => null,
    };
    if (period is! String ||
        period.isEmpty ||
        period.length > 64 ||
        period == _refused ||
        end == null ||
        remaining is! int ||
        remaining <= 0 ||
        remaining > const Duration(days: 7).inMilliseconds) {
      _finish();
      return;
    }
    final deadline = plugin.askedAt.add(Duration(milliseconds: remaining));
    final same = period == _period;
    if (same && !deadline.isBefore(_deadline!)) return;
    if (!same) _finish();
    _period = period;
    _deadline = deadline;
    _end?.cancel();
    final left = deadline.difference(plugin.steadyNow());
    if (left <= Duration.zero) return _expire();
    _end = Timer(left, _expire);
    if (same) return;
    _server = switch (values?['server']) {
      final String version => version,
      _ => null,
    };
    _send = Timer.periodic(const Duration(seconds: 15), (_) => unawaited(_flush()));
    final saved = store.read(_key);
    if (_declined == period || saved == period) {
      _declined = period;
    } else {
      if (saved != null) unawaited(store.write(_key, null));
      _stream = _newStream();
      _number = 0;
      _cursor = max(_cursor, journal._added - journal._entries.length);
      journal._onError = _error;
      _sample = Timer.periodic(const Duration(seconds: 10), (_) => unawaited(_look()));
      until.value = end;
    }
    scheduleMicrotask(_flush);
  }

  /// Stop locally first, including when the server is away. Retry only the refusal.
  void turnOff() {
    if (!_active || until.value == null) return;
    _declined = _period;
    unawaited(store.write(_key, _period));
    _stopCollecting();
    unawaited(_flush());
  }

  void _stopCollecting() {
    journal._onError = null;
    _sample?.cancel();
    _stopWatching?.call();
    _stopWatching = null;
    _previous = null;
    // A later collection must not pick up the discarded batch through the journal.
    if (_stream != null) _cursor = journal._added;
    _stream = null;
    _pending = null;
    _urgent = false;
    until.value = null;
  }

  void _expire() {
    _refused = _period;
    if (store.read(_key) == _period) unawaited(store.write(_key, null));
    _finish();
  }

  void _finish() {
    _stopCollecting();
    _period = null;
    _end?.cancel();
    _send?.cancel();
  }

  bool get _opening {
    final queue = player();
    return queue != null &&
        (queue.state.value.phase == QueuePhase.loading ||
            queue.state.value.phase == QueuePhase.open && queue.playback.state.value.phase == PlaybackPhase.loading);
  }

  void _error() {
    if (_urgent) return;
    _urgent = true;
    scheduleMicrotask(_flush);
  }

  Future<void> _look() async {
    final queue = player();
    if (_looking || !_active) return;
    if (queue == null ||
        !queue.hasVideo ||
        _private ||
        _opening ||
        queue.playback.state.value.phase != PlaybackPhase.playing) {
      _previous = null;
      return;
    }
    final playback = queue.playback;
    final state = playback.state.value;
    final stream = _stream;
    _stopWatching ??= queue.isUnnoted.listen((_) {
      _privacyChanges++;
      _previous = null;
    });
    final changes = _privacyChanges;
    final stats = playback.liveStats;
    final view = stats.view;
    _looking = true;
    try {
      final before = _previous?.view == view ? _previous : null;
      final sample = await stats.measureHere(fresh: before == null);
      final work = await playback.getPictureWork().timeout(positionLimit, onTimeout: () => null);
      if (!_active || stream != _stream || view != stats.view || _private || _opening || changes != _privacyChanges) {
        return;
      }
      // The player counts from opening, including any private interval. Use only two public readings.
      _previous = (view: view, sample: sample, dropped: work?.dropped);
      final incoming = LiveStats.incomingBetween(before?.sample, sample);
      final dropped = switch ((before?.dropped, work?.dropped)) {
        (final first?, final last?) when last >= first => last - first,
        _ => null,
      };
      journal.add(
        'Playback ${state.method?.value ?? "?"} at ${playback.position.value}, buffer ${sample?.buffer ?? "?"}, '
        'incoming ${incoming ?? "?"} bit/s, dropped ${dropped ?? "?"}',
      );
    } on Exception {
      // A player can have gone away between the two questions.
    } finally {
      _looking = false;
    }
  }

  // Even a control character can become six bytes in JSON. Leave room for the envelope under 256 KiB.
  // Small batches also bound the time spent on encoding on TVs.
  static const _limit = 40000;

  String _next() {
    final text = StringBuffer();
    if (_number == 0) {
      final head = writeReport(
        app: app,
        device: device,
        server: _server,
        capabilities: capabilities(),
        journal: Journal()..now = journal.now,
        isClockWrong: isClockWrong(),
      );
      text.write(withoutSecrets(head));
    }
    final first = journal._added - journal._entries.length;
    if (_cursor < first) {
      text.writeln('[${first - _cursor} journal entries missing]');
      _cursor = first;
    }
    for (final line in journal._entries.skip(_cursor - first)) {
      if (text.length + line.length + 1 > _limit) break;
      text.writeln(line);
      _cursor++;
    }
    return text.toString();
  }

  // A device can include its own description and the hidden words can change while we are offline.
  String _clean(String text) {
    final clean = journal._hide(text);
    return clean.length <= _limit ? clean : '${clean.substring(0, _limit - 32)}\n[report cut short]\n';
  }

  Future<void> _flush() async {
    if (_busy || !_active) return;
    _urgent = false;
    if (_opening || _private && _stream != null) return;
    final period = _period;
    final stream = _stream;
    final off = period == _declined;
    _busy = true;
    try {
      if (!off && _pending == null) {
        final text = _next();
        if (text.isEmpty) return;
        _pending = text;
        _number++;
      }
      final more = _cursor < journal._added;
      final answer = await client.sendWhenReady(
        'POST',
        '/everyfin/api/debug/1/batch',
        body: () {
          if (!_active || period != _period || stream != _stream || _opening || !off && _private) {
            throw Exception('Debug information is no longer being sent');
          }
          return {
            'period': period,
            if (off) 'off': true else ...{'stream': stream, 'number': _number, 'text': _clean(_pending!)},
          };
        },
      );
      if (!_active || period != _period || stream != _stream || answer is! Map || answer['state'] != 'ok') return;
      if (off) {
        _refused = period;
        _finish();
        await plugin.ask();
      } else {
        _pending = null;
        if (more) _urgent = true;
      }
    } on RequestRejected catch (error) {
      if (period == _period && _here && [401, 403, 404].contains(error.statusCode)) {
        _refused = period;
        _finish();
        if (error.statusCode == 404 && !_opening) await plugin.ask();
      }
    } on Exception {
      // Keep the same number and text for the next attempt. Everything else waits in the journal itself.
    } finally {
      _busy = false;
      if (_active && (_urgent || stream != _stream || period != _period)) Timer.run(_flush);
    }
  }

  static String _newStream() {
    final random = Random.secure();
    return [8, 4, 4, 4, 12].map((n) => List.generate(n, (_) => random.nextInt(16).toRadixString(16)).join()).join('-');
  }
}
