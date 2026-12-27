import 'dart:async';

import 'package:core/core.dart';

import 'fake_time.dart';
import 'playback_test.dart' show FakePlayer, FakeSession, TestContext;

/// As measured on a Samsung TV of 2021: a jump in a film takes a little more than a tenth of a second. It ends where the
/// picture can start next, on the side that the player comes from. For up to half a second after that the player still
/// names the place it was sent to.
class PretendedTv extends FakePlayer {
  PretendedTv(this.time);

  final FakeTime time;

  /// How far apart the places are where the picture of a file can start.
  Duration every = const Duration(seconds: 5);
  Duration seekTime = const Duration(milliseconds: 120);
  Duration echo = const Duration(milliseconds: 300);

  /// Whether a jump back ends at the next place as well.
  bool isAlwaysPast = false;

  @override
  TvSession get current => super.current as TvSession;

  @override
  FakeSession newSession(Uri uri) => TvSession(uri, this);
}

class TvSession extends FakeSession {
  TvSession(Uri uri, this._tv) : super(uri, _tv);

  final PretendedTv _tv;
  Duration _place = Duration.zero;
  DateTime? _movingSince;
  ({Duration place, DateTime until})? _echo;

  /// When the picture came after each jump, and where.
  final pictures = <({DateTime at, Duration place})>[];

  /// How often it was asked where it is.
  int questions = 0;

  List<int> get places => [for (final picture in pictures) picture.place.inSeconds];

  @override
  Duration get position => switch (_movingSince) {
    final DateTime since => _place + _tv.time.now().difference(since),
    null => _place,
  };

  @override
  set position(Duration place) {
    _place = place;
    _movingSince = _movingSince == null ? null : _tv.time.now();
  }

  @override
  Future<void> play() async {
    await super.play();
    _movingSince ??= _tv.time.now();
  }

  @override
  Future<void> pause() async {
    await super.pause();
    _place = position;
    _movingSince = null;
  }

  @override
  Future<void> seek(Duration target, {Duration early = Duration.zero, Duration late = Duration.zero}) async {
    log.add('seek ${target.inSeconds}');
    final (from, isMoving) = (position, _movingSince != null);
    _place = from;
    _movingSince = null;
    await Future<void>.delayed(_tv.seekTime);
    if (!canSeek) {
      _movingSince = isMoving ? _tv.time.now() : null;
      throw const PlayerException('No answer from the player');
    }

    final steps = target.inMicroseconds / _tv.every.inMicroseconds;
    _place = _tv.every * (target >= from || _tv.isAlwaysPast ? steps.ceil() : steps.floor());
    _movingSince = isMoving ? _tv.time.now() : null;
    _echo = (place: target, until: _tv.time.now().add(_tv.echo));
    pictures.add((at: _tv.time.now(), place: _place));
  }

  @override
  Future<Duration> getPosition() async {
    questions++;
    return switch (_echo) {
      // Its clock does not go on in a pause.
      (:final place, :final until) when _movingSince == null || _tv.time.now().isBefore(until) => place,
      _ => position,
    };
  }
}

/// A film on such a TV, with a clock that goes on only when told to.
class TvContext extends TestContext {
  TvContext._(this.time, {super.isDirect, super.canConvert, super.relay, super.container, super.capabilities});

  /// Has played for a while.
  static Future<TvContext> play({
    bool isDirect = true,
    bool canConvert = true,
    PlaylistRelay? relay,
    String container = 'mkv',
    PlaybackCapabilities capabilities = tvCapabilities,
    Duration until = const Duration(seconds: 20),
    void Function(PretendedTv tv)? prepare,
  }) async {
    final time = FakeTime();
    final ctx = TvContext._(
      time,
      isDirect: isDirect,
      canConvert: canConvert,
      relay: relay,
      container: container,
      capabilities: capabilities,
    );
    prepare?.call(ctx.player);
    await time.run(() async {
      Timer.periodic(tick, (_) => ctx.sut.tick());
      unawaited(ctx.sut.start(ctx.item));
    });
    await time.pass(until);
    return ctx;
  }

  static const tick = Duration(milliseconds: 500);

  final FakeTime time;

  @override
  late final PretendedTv player = PretendedTv(time);

  @override
  DateTime get now => time.now();

  /// Where the picture is.
  Duration get place => player.current.position;

  /// Moves on without waiting for the picture.
  Future<void> seek(Duration target) => time.run(() async => unawaited(sut.seekTo(target)));

  /// The same for one press.
  Future<void> press(Duration step) => time.run(() async => unawaited(sut.seekBy(step)));
}

const tvCapabilities = PlaybackCapabilities(
  containers: ['mov', 'mp4', 'mkv', 'ts'],
  video: [VideoSupport(codec: 'h264', maxLevel: 51)],
  audioCodecs: ['aac', 'ac3'],
  segmentFormat: SegmentFormat.ts,
  segmentVideoCodecs: ['h264'],
  segmentAudioCodecs: ['aac'],
  overshoots: true,
);
