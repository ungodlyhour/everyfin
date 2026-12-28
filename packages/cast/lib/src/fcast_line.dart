import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'cast_exception.dart';
import 'cast_line.dart';
import 'cast_message.dart';
import 'constants.dart';
import 'flat.dart';

const fcastPort = 46899;

/// The reference receiver reports twice a second while playing. Allow thirty missing updates.
const _legacySilence = Duration(seconds: 15);

abstract interface class FCastChannel {
  Stream<Uint8List> get incoming;
  void add(Uint8List bytes);
  Future<void> secure(String fingerprint);
  void cut();
}

enum FCastState { idle, buffering, playing, paused, ended }

typedef FCastFormats = ({Set<String> protocols, Set<String> containers, Set<String> video, Set<String> audio});

/// Each message says only what changed. The address identifies a load, never a request to fetch anything here.
class FCastUpdate {
  const FCastUpdate({
    this.state,
    this.position,
    this.duration,
    this.volume,
    this.speed,
    this.url,
    this.title,
    this.endedUrl,
    this.failed = false,
    this.stopped = false,
  });

  final FCastState? state;
  final Duration? position;
  final Duration? duration;
  final double? volume;
  final double? speed;
  final String? url;
  final String? title;
  final String? endedUrl;
  final bool failed;
  final bool stopped;
}

/// One sender connection. Only a receiver advertising a public key can be offered version 4.
class FCastLine {
  FCastLine._(this._channel, this._fingerprint, this._advertised);

  static Future<FCastLine> open(FCastChannel channel, {String? fingerprint, int? advertisedVersion}) async {
    final line = FCastLine._(channel, fingerprint, advertisedVersion);
    line._subscription = channel.incoming.listen(line._read, onDone: line._lost, onError: (_) => line._lost());
    line._send(11, {'version': fingerprint == null ? 3 : 4});
    // The first version had no greeting at all.
    if (fingerprint == null && (advertisedVersion ?? 1) == 1) {
      line._legacy = Timer(const Duration(seconds: 1), () => line._begin(1));
    }
    try {
      await line._ready.future.timeout(openLimit);
    } on TimeoutException {
      line.cut();
      throw const CastUnanswered('FCast greeting');
    }
    return line;
  }

  final FCastChannel _channel;
  final String? _fingerprint;
  final int? _advertised;
  bool _introduced = false;
  final _ready = Completer<void>();
  final _ended = Completer<LineEnd>();
  final _heard = StreamController<FCastUpdate>.broadcast();
  late final StreamSubscription<Uint8List> _subscription;
  Timer? _legacy;
  Timer? _idle;
  Timer? _progress;
  Timer? _window;
  Timer? _partial;
  int _packets = 0;
  bool _upgrading = false;
  int _version = 0;
  FCastFormats? _formats;
  FCastUpdate? _media;
  String? _idleUrl;
  final _queue = <FCastUpdate>[];
  FCastUpdate? _playback;
  double? _volume;

  int get version => _version;
  FCastFormats? get formats => _formats;
  FCastUpdate? get media => _media;
  FCastUpdate? get playback => _playback;
  double? get volume => _volume;
  Stream<FCastUpdate> get heard => _heard.stream;
  Future<LineEnd> get ended => _ended.future;

  void play({
    required String url,
    required String container,
    required String title,
    Duration from = Duration.zero,
    Map<String, String> headers = const {},
    double speed = 1,
  }) {
    if (_ended.isCompleted) {
      throw const CastLineOver(LineEnd.closed);
    }
    if (_version == 4) {
      final item = Flat([
        container,
        url,
        from,
        null,
        speed,
        if (headers.isEmpty)
          null
        else
          [
            for (final pair in headers.entries) Flat([pair.key, pair.value]),
          ],
        title,
      ]);
      // Desktop 3.0.4 drops request headers when it translates a single item for its player.
      // It keeps them on queue entries. The next title is still ours to choose.
      if (headers.isEmpty) {
        _flat(1, [1, item]);
      } else {
        _flat(1, [
          2,
          Flat([
            [
              Flat([item]),
            ],
          ]),
        ]);
      }
    } else {
      _send(1, {
        'container': container,
        'url': url,
        'time': _seconds(from),
        if (_version >= 2) 'speed': speed,
        if (_version >= 2 && headers.isNotEmpty) 'headers': headers,
        if (_version >= 3) 'metadata': {'type': 0, 'title': title},
      });
    }
    _progress?.cancel();
    _idleUrl = null;
    _media = FCastUpdate(url: url, title: title);
    _queue.clear();
    if (_version == 4 && headers.isNotEmpty) {
      _queue.add(_media!);
    }
  }

  static double _seconds(Duration time) => time.inMicroseconds / Duration.microsecondsPerSecond;
  void pause() => _version == 4 ? _flat(4, [FCastState.paused.index]) : _send(2);
  void resume() {
    _version == 4 ? _flat(4, [FCastState.playing.index]) : _send(3);
    _watchLegacy(FCastState.playing);
  }

  void stop() {
    _version == 4 ? _flat(8, []) : _send(4);
    _watchLegacy(FCastState.idle);
    _queue.clear();
    _idleUrl = null;
    _media = null;
  }

  void seek(Duration time) => _version == 4 ? _flat(2, [time]) : _send(5, {'time': _seconds(time)});
  void setVolume(double volume) => _version == 4 ? _flat(3, [volume]) : _send(8, {'volume': volume});
  void setSpeed(double speed) {
    if (_version >= 2) {
      _version == 4 ? _flat(5, [speed]) : _send(10, {'speed': speed});
    }
  }

  void cut() => _finish(LineEnd.left);
  void _lost() => _finish(LineEnd.closed);

  void _finish(LineEnd end) {
    if (_ended.isCompleted) {
      return;
    }
    _ended.complete(end);
    if (!_ready.isCompleted) {
      _ready.completeError(CastLineOver(end));
    }
    _legacy?.cancel();
    _window?.cancel();
    _partial?.cancel();
    _idle?.cancel();
    _progress?.cancel();
    unawaited(_subscription.cancel());
    _channel.cut();
    unawaited(_heard.close());
  }

  void _watchLegacy(FCastState state) {
    // Desktop 3.0.4 still pings after a local stop without sending idle to legacy senders.
    if (_version < 4 && !_ended.isCompleted) {
      _progress?.cancel();
      if (state == FCastState.playing) {
        _progress = Timer(_legacySilence, () => _finish(LineEnd.silent));
      }
    }
  }

  void _active() {
    if (_version >= 2) {
      _idle?.cancel();
      const interval = Duration(seconds: 3);
      _idle = Timer(interval, () {
        _send(12);
        _idle = Timer(interval, () => _finish(LineEnd.silent));
      });
    }
  }

  int get _maximum => _version == 4 ? 512 * 1024 : 32000;
  void _flat(int kind, List<Object?> fields) => _write(20, Flat([kind, Flat(fields)]).write());
  void _send(int code, [Json? json]) => _write(code, json == null ? const [] : utf8.encode(jsonEncode(json)));
  void _write(int code, List<int> body) {
    if (body.length >= _maximum) {
      throw const FormatException('FCast message too long');
    }
    if (!_ended.isCompleted) {
      final packet = Uint8List(5 + body.length);
      ByteData.sublistView(packet).setUint32(0, body.length + 1, Endian.little);
      packet[4] = code;
      packet.setAll(5, body);
      _channel.add(packet);
    }
  }

  final _length = Uint8List(4);
  Uint8List? _packet;
  int _used = 0;
  void _read(Uint8List bytes) {
    if (bytes.isNotEmpty) {
      _legacy?.cancel();
    }
    try {
      var at = 0;
      while (at < bytes.length && !_ended.isCompleted) {
        if (_upgrading) {
          throw const FormatException('Plaintext after Version');
        }
        // Even a silent first-generation device must finish a message it has begun.
        _partial ??= Timer(answerLimit, () => _finish(LineEnd.silent));
        final part = _packet ?? _length;
        final count = min(part.length - _used, bytes.length - at);
        part.setRange(_used, _used + count, bytes, at);
        _used += count;
        at += count;
        if (_used != part.length) {
          return;
        }
        _used = 0;
        if (_packet == null) {
          final size = ByteData.sublistView(_length).getUint32(0, Endian.little);
          if (size == 0 || size > _maximum) {
            throw const FormatException('Bad FCast size');
          }
          _packet = Uint8List(size);
        } else {
          _packet = null;
          _partial?.cancel();
          _partial = null;
          _take(part.first, Uint8List.sublistView(part, 1));
        }
      }
    } catch (_) {
      // Invalid offsets, types, UTF-8 or numbers belong to this connection alone.
      _finish(LineEnd.damaged);
    }
  }

  void _begin(int version) {
    _legacy?.cancel();
    if (_version != 0 ||
        version < (_advertised ?? 1) ||
        _introduced && version != 3 ||
        (_fingerprint != null) != (version >= 4)) {
      throw const FormatException('Unexpected FCast version');
    }
    _version = min(4, version);
    if (_version == 4) {
      _upgrading = true;
      unawaited(_upgrade());
    } else if (_version == 3) {
      _send(14, {'appName': 'Everyfin', 'displayName': 'Everyfin'});
      _send(17, {
        'event': {'type': 1},
      });
    }
    if (_version < 3 || _version == 3 && _introduced) {
      _ready.complete();
      _active();
    }
  }

  Future<void> _upgrade() async {
    try {
      await _channel.secure(_fingerprint!);
      _upgrading = false;
      _flat(6, [
        Flat(['Everyfin', 'Everyfin']),
      ]);
    } catch (_) {
      _finish(LineEnd.damaged);
    }
  }

  static Duration? _fromSeconds(Object? seconds) => seconds is num ? _time(seconds.toDouble() * 1000000) : null;
  static Duration? _time(num? micros) =>
      micros != null && micros >= 0 && micros <= const Duration(days: 365).inMicroseconds
      ? Duration(microseconds: micros.round())
      : null;

  void _take(int code, Uint8List bytes) {
    // Bound work and pending updates even when every packet fits.
    _window ??= Timer(const Duration(seconds: 1), () {
      _window = null;
      _packets = 0;
    });
    if (++_packets > 256) {
      throw const FormatException('Too many FCast messages');
    }
    if (_ready.isCompleted) {
      _active();
    }
    if (_version == 0 && _fingerprint != null && code != 11) {
      throw const FormatException('Plaintext before Version');
    }
    if (code == 12 || code == 13) {
      if (bytes.isNotEmpty) {
        throw const FormatException('Heartbeat with a body');
      }
      if (code == 12) {
        _send(13);
      }
      return;
    }
    if (_version == 4) {
      if (code != 20) {
        throw const FormatException('Unexpected FCast packet');
      }
      _readFlat(FlatReader(bytes));
      return;
    }
    final words = jsonDecode(utf8.decode(bytes)) as Json;
    switch (code) {
      case 11:
        _begin(words['version']! as int);
      case 6:
        const states = [FCastState.idle, FCastState.playing, FCastState.paused];
        _tell(
          FCastUpdate(
            state: states[words['state']! as int],
            position: _fromSeconds(words['time']),
            duration: _fromSeconds(words['duration']),
            speed: (words['speed'] as num?)?.toDouble(),
          ),
        );
      case 7:
        _tell(FCastUpdate(volume: (words['volume']! as num).toDouble()));
      case 9:
        _tell(const FCastUpdate(failed: true));
      case 14 || 15:
        if (code == 14 && !_introduced) {
          _introduced = true;
          if (_version == 3) {
            _ready.complete();
            _active();
          }
        }
        if (words['playData'] case final Json play) {
          _tell(
            FCastUpdate(url: play['url'] as String? ?? '', title: (play['metadata'] as Json?)?['title'] as String?),
          );
        } else if (code == 15) {
          _tell(const FCastUpdate(state: FCastState.idle));
        }
      case 19:
        if (words['event'] case {'type': 1, 'item': {'url': final String url}}) {
          if ((_media?.url ?? _idleUrl) == url) {
            _tell(FCastUpdate(state: FCastState.ended, endedUrl: url));
          }
        }
    }
  }

  void _readFlat(FlatReader packet) {
    final kind = packet.byte(0);
    final body = packet.table(1)!;
    switch (kind) {
      case 7:
        if (body.table(0) == null) {
          throw const FormatException('No receiver information');
        }
        final media = body.table(1)?.table(0);
        if (media != null) {
          _formats = (
            protocols: media.formats(0),
            containers: media.formats(1),
            video: media.formats(2),
            audio: media.formats(3),
          );
        }
        _ready.complete();
        _active();
      case 1:
        _queue.clear();
        final source = body.table(1)!;
        if (body.byte(0) == 2) {
          final selected = source.byte(1);
          // Only the selected item can be ours. Keep the places of the rest without copying
          // a whole queue of titles and addresses out of an untrusted packet.
          for (var i = 0; i < 256 && source.element(0, i) != null; i++) {
            _queue.add(_item(i == selected ? source.element(0, i)?.table(0) : null));
          }
          _select(selected);
        } else {
          _tell(_item(body.byte(0) == 1 ? source : null));
        }
      case 11:
        final at = _index(body, 1, inserting: true);
        if (at == null || _queue.length >= 256) {
          _queue.clear();
        } else {
          _queue.insert(at, _item(body.table(0)?.table(0)));
        }
      case 12:
        final at = _index(body, 0);
        if (at == null) {
          _queue.clear();
        } else {
          _queue.removeAt(at);
        }
      case 15:
        _select(_index(body, 0));
      case 2:
        _tell(FCastUpdate(position: _time(body.micros(0)), duration: _time(body.micros(1))));
      case 3:
        _tell(FCastUpdate(volume: body.number(0)));
      case 4:
        _tell(FCastUpdate(state: FCastState.values[body.byte(0)]));
      case 5:
        _tell(FCastUpdate(speed: body.number(0)));
      case 8:
        _tell(const FCastUpdate(state: FCastState.idle, stopped: true));
      case 23:
        if (![2, 3, 4].contains(body.byte(0))) {
          _tell(const FCastUpdate(failed: true));
        }
    }
  }

  FCastUpdate _item(FlatReader? item) => FCastUpdate(url: item?.text(1) ?? '', title: item?.text(6));

  int? _index(FlatReader body, int field, {bool inserting = false}) {
    final last = _queue.length - (inserting ? 0 : 1);
    final at = switch (body.byte(field)) {
      1 => body.table(field + 1)?.byte(0),
      2 => 0,
      3 => last,
      _ => null,
    };
    return at != null && at >= 0 && at <= last ? at : null;
  }

  void _select(int? at) => _tell(at == null ? _item(null) : _queue.elementAtOrNull(at) ?? _item(null));

  void _tell(FCastUpdate update) {
    if (update.volume case final double level) {
      if (!(level >= 0 && level <= 1)) {
        throw const FormatException('Bad volume');
      }
      _volume = level;
    }
    if (update.url != null) {
      _idleUrl = null;
      _media = update;
    }
    if (update.state != null) {
      _watchLegacy(update.state!);
      _playback = update;
      if (update.state == FCastState.idle || update.state == FCastState.ended) {
        if (update.stopped) _queue.clear();
        _idleUrl = _version == 3 && update.state == FCastState.idle ? _media?.url ?? _idleUrl : null;
        _media = null;
      }
    }
    _heard.add(update);
  }
}
