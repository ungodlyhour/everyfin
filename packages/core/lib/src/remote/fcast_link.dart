import 'dart:async';

import 'package:cast/fcast.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/item_abilities.dart';
import '../library/item_facts.dart';
import '../playback/capabilities.dart';
import '../playback/open_streams.dart';
import '../playback/planner.dart';
import '../playback/play_queue.dart';
import '../playback/playback.dart';
import '../playback/player.dart';
import '../playback/reporter.dart';
import '../ports.dart';
import 'cast_carrier.dart';
import 'cast_link.dart';
import 'cast_news.dart';
import 'cast_page.dart';
import 'remote_link.dart';
import 'remote_player.dart' show RemotePlace, RemoteQueue, RemoteQueueControl;

typedef FCastAdmission = ({CastSender sender, Future<void> Function() end});
typedef _Admit = Future<FCastAdmission> Function(Future<void> cancelled);

/// A sign-in lasts through the last server answer, even when the receiver has already gone.
class _Entry {
  _Entry(
    JellyfinClient client,
    Logger logger,
    OpenStreams streams,
    _Admit admit,
    Future<void> previous,
    FCastFormats? formats,
    this.queue,
  ) {
    streams.add(client, _returned.future, awaited: Future.value());
    ready = previous.then((_) async {
      if (_cancelled.isCompleted) throw _cancelledPlay;
      final access = await admit(_cancelled.future);
      _end = access.end;
      sender = access.sender;
      viewer = JellyfinClient(
        route: client.route,
        transport: client.transport,
        token: sender.token,
        identity: ClientIdentity(
          client: client.identity.client,
          version: client.identity.version,
          device: sender.device,
          deviceId: sender.deviceId,
        ),
      );
      reports = PlaybackReporter(client: viewer, logger: logger, queue: queue, streams: streams);
      planner = PlaybackPlanner(client: viewer, findCapabilities: () => _profile(formats));
    });
  }

  final PlayQueue queue;
  final _returned = Completer<void>();
  final _cancelled = Completer<void>();
  final pending = <Future<void>>{};
  late final Future<void> ready;
  late final CastSender sender;
  late final JellyfinClient viewer;
  late final PlaybackReporter reports;
  late final PlaybackPlanner planner;
  Future<void> Function()? _end;

  // Leave the full return registered with OpenStreams. The person leaving need only
  // wait a little for it, even if PlaybackInfo never answers.
  Future<void> release() {
    _cancelled.complete();
    final done = _drain();
    return pending.isEmpty ? done.timeout(lastReportLimit, onTimeout: () {}) : Future.value();
  }

  Future<void> _drain() async {
    try {
      // No further plan can be started with this entry.
      await Future.wait(pending.toList());
      if (_end case final end?) {
        await reports.isDone;
        await end();
      }
    } finally {
      _returned.complete();
    }
  }
}

const _cancelledPlay = RemoteLinkFailed(RemotePlayerProblem.failed, 'FCast playback cancelled');

/// A move names an entry, not an index that would change when someone adds a title.
class _Request {
  _Request(List<BaseItemDto> items, int start, this.from, this.tracks)
    : replacement = [...items],
      index = start,
      entry = null,
      queue = null;
  _Request.move(this.queue, this.entry, this.from, this.tracks) : replacement = null, index = 0;

  final PlayQueue? queue;
  final List<BaseItemDto>? replacement;
  final int index;
  final QueueEntry? entry;
  final Duration from;
  final TrackChoice tracks;
  BaseItemDto get item => entry?.item ?? replacement![index];

  void apply(PlayQueue queue, BaseItemDto full) {
    if (replacement case final items?) {
      items[index] = full;
      queue.replace(items, start: index);
    } else {
      queue.goTo(entry);
      queue.update((old) => identical(old, item) ? full : old);
    }
  }

  RemotePlace get place => (
    queue: RemoteQueue(
      items: replacement ?? [for (final e in queue!.state.value.entries) e.item],
      index: entry == null ? index : queue!.state.value.entries.indexOf(entry!),
    ),
    position: from,
    tracks: tracks,
  );
}

/// Only this load can update its place, keep the conversion alive or return its channel.
class _Film {
  _Film(this.item, this.plan, this.url, this.tracks, this.position, this.length, this.reports);
  final BaseItemDto item;
  final PlaybackPlan plan;
  final String url;
  final TrackChoice tracks;
  final PlaybackReporter reports;
  late final String entryId;
  Duration position;
  Duration? length;
  FCastState state = FCastState.buffering;
  Timer? _deadline;
  Timer? _progress;
  bool get started => _progress != null;
  bool get canSeek => !item.isTvChannel && length != null;

  PlaybackSnapshot snapshot(int volume, {bool ended = false}) => PlaybackSnapshot(
    itemId: item.id!,
    plan: plan,
    position: position,
    isPaused: state == FCastState.paused,
    canSeek: canSeek,
    volume: PlaybackVolume(level: volume, isMuted: volume == 0),
    entryId: entryId,
    audioIndex: tracks.audioIndex,
    subtitleIndex: tracks.subtitleIndex,
    isAtEnd: ended,
  );

  // After a change wait for the address (always on 3), or for Playing and a
  // clock near the requested start. On 4 these can arrive in either order.
  // On 1 and 2 the first tick can equal the old place after a quick Next.
  // Keep that one until a second tick confirms that the clock is moving.
  Duration? _previous;
  FCastUpdate? _early;

  bool accept(FCastUpdate update, int version) {
    final previous = _previous;
    if (previous != null && update.url != url) {
      if (version == 3) return false;
      final time = update.position;
      if (time == null) {
        if (version == 4 && update.state != null) _early = update;
        return false;
      }
      if (version < 3 && update.state != FCastState.playing) return false;
      const firstTick = Duration(seconds: 2);
      final follows = _early?.position == previous && time > previous && time - previous <= firstTick;
      if (!follows) {
        if ((time - position).abs() > firstTick) return false;
        if (previous > position && time >= previous) {
          if (version < 3 && time == previous) _early = update;
          return false;
        }
      }
    }
    state = update.state ?? _early?.state ?? state;
    _early = null;
    _previous = null;
    return true;
  }

  void sent(String id, void Function() timeout, {required Duration? previous}) {
    _previous = previous;
    entryId = id;
    _deadline = Timer(castPatience, timeout);
    if (plan.isChannel) {
      unawaited(reports.claim(plan));
      unawaited(reports.handOver(plan));
    }
  }

  void start(int Function() level) {
    _deadline?.cancel();
    unawaited(reports.start(snapshot(level())));
    _progress = Timer.periodic(progressReportInterval, (_) => unawaited(reports.progress(snapshot(level()))));
  }

  void detach() {
    _deadline?.cancel();
    _progress?.cancel();
  }

  void finish(int volume, {bool ended = false}) {
    detach();
    if (ended) {
      final duration = length ?? Duration.zero;
      position = Playback.endOfTitle(item, position > duration ? position : duration);
    }
    unawaited(started ? reports.stop(snapshot(volume, ended: ended)) : reports.abandon(plan));
  }
}

enum _Phase { ready, admitting, prepared, withdrawn, planning, sent, playing, afterIdle, left }

/// During a move the previous film can still be playing. After idle it can only be identified,
/// never updated. An occupied receiver remains theirs until we send the load.
class _State {
  const _State(this.phase, {this.entry, this.film, this.request, this.theirs = false, this.retry});
  final _Phase phase;
  final _Entry? entry;
  final _Film? film;
  final _Request? request;
  final bool theirs;
  final _Request? retry;
  _Film? get active => phase == _Phase.afterIdle ? null : film;
}

enum _Event { ask, admitted, sent, refused, playing, idle, ended, error, timeout, unused, stop, taken, lost, leave }

/// The receiver knows only a stream. The queue, choice of tracks and reports to the server stay here.
class FCastLink implements CastLink, RemoteQueueControl {
  FCastLink({
    required this.device,
    required JellyfinClient client,
    required Logger logger,
    required OpenStreams streams,
    required _Admit letIn,
    required void Function(CastStep step) onStep,
    required void Function(CastTrouble trouble) onTrouble,
  }) : _client = client,
       _logger = logger,
       _streams = streams,
       _letIn = letIn,
       _onStep = onStep,
       _onTrouble = onTrouble;

  @override
  final CastNeighbour device;
  final JellyfinClient _client;
  final Logger _logger;
  final OpenStreams _streams;
  final _Admit _letIn;
  final void Function(CastStep step) _onStep;
  final void Function(CastTrouble trouble) _onTrouble;
  FCastLine? _line;
  RemoteListener? _onTold;
  void Function(RemotePlayerProblem)? _onProblem;
  double _volume = 1;
  double _audible = 1;

  _State _state = const _State(_Phase.ready);
  int _turn = 0;
  Future<void> _ending = Future.value();
  Timer? _grace;

  @override
  RemotePlace? get failedPlace => _state.retry?.place;
  @override
  bool get canRetry => !isTheirs && _state.retry != null;

  @override
  Future<void> retry() async {
    if (!canRetry) throw _cancelledPlay;
    await _begin(_state.retry);
  }

  @override
  Future<void> jumpTo(int index) async {
    final chosen = _queue.entries.elementAtOrNull(index);
    if (chosen == null || _film == null) throw _cancelledPlay;
    await _move(chosen);
  }

  /// A replacement question only applies to what was on in this turn.
  int get turn => _turn;
  @override
  bool get isPreparingQueue => _state.request != null;
  bool get hasFilm => _state.active != null;
  bool get isPrepared => _state.phase == _Phase.prepared;
  @override
  bool get isTheirs => _state.theirs;
  @override
  bool get isLeft => _state.phase == _Phase.left;
  @override
  String? get title => isTheirs ? _line?.media?.title : _item?.name;
  _Film? get _film => _state.active;
  BaseItemDto? get _item => _film?.item;
  bool get _canSeek => _film?.canSeek ?? false;
  QueueState get _queue => _state.entry?.queue.state.value ?? const QueueState();

  bool _canConvert({required bool audio}) {
    final formats = _line!.formats;
    return formats == null ||
        formats.containers.contains('hls') &&
            formats.audio.contains('aac') &&
            (audio || formats.video.contains('h264'));
  }

  bool get _canChangeTracks =>
      _item != null && !_item!.isTvChannel && _canConvert(audio: _item!.mediaType == MediaType.audio);
  int get _level => (_volume * PlaybackVolume.highest).round();

  void connect(FCastLine line) {
    _line = line;
    _volume = line.volume ?? 1;
    if (line.media != null || _busy(line.playback?.state)) {
      _change(_Event.taken);
    }
    line.heard.listen(_hear, onDone: () => _change(_Event.lost));
    _onStep(CastStep.ready);
  }

  static bool _busy(FCastState? state) =>
      state == FCastState.playing || state == FCastState.paused || state == FCastState.buffering;

  @override
  void follow({required RemoteListener onTold, required void Function(RemotePlayerProblem problem) onProblem}) {
    _onTold = onTold;
    _onProblem = onProblem;
    _tell();
  }

  void _tell({bool isStopped = false}) =>
      _onTold?.call(session, isHeld: _film?.state == FCastState.buffering, isTheirs: isTheirs, isStopped: isStopped);

  @override
  SessionInfoDto get session {
    final queue = _queue;
    return SessionInfoDto({
      'Id': device.id,
      'DeviceId': device.id,
      'DeviceName': device.name,
      'SupportsRemoteControl': true,
      'SupportedCommands': [
        GeneralCommandType.setVolume.value,
        GeneralCommandType.mute.value,
        GeneralCommandType.unmute.value,
        if (_canChangeTracks) ...[
          GeneralCommandType.setAudioStreamIndex.value,
          GeneralCommandType.setSubtitleStreamIndex.value,
        ],
      ],
      if (_item case final item?) ...{
        'NowPlayingItem': {
          ...item.json,
          'RunTimeTicks': _film!.length?.inTicks,
          'MediaStreams': [for (final stream in _film!.plan.source.mediaStreams) stream.json],
        },
        'NowPlayingQueue': [
          for (final entry in queue.entries) {'Id': entry.item.id, 'PlaylistItemId': entry.id},
        ],
        'PlaylistItemId': queue.current!.id,
      },
      'PlayState': {
        'VolumeLevel': _level,
        'IsMuted': _level == 0,
        'IsPaused': _film?.state == FCastState.paused,
        'PositionTicks': _film?.position.inTicks ?? 0,
        'CanSeek': _canSeek,
        'MediaSourceId': ?_film?.tracks.sourceId,
        'AudioStreamIndex': ?_film?.tracks.audioIndex,
        'SubtitleStreamIndex': ?_film?.tracks.subtitleIndex,
      },
    });
  }

  /// All changes of ownership, request and film happen synchronously here. A server result may
  /// enter only in the turn that asked for it. Closing an entry does not wait on the UI thread.
  void _change(_Event event, {_Request? request, _Film? loaded}) {
    if (isLeft) return;
    final old = _state;
    final entry = old.entry;
    final film = old.film;
    switch (event) {
      case _Event.ask:
        _grace?.cancel();
        if (old.phase == _Phase.afterIdle) {
          film!.finish(_level);
          _ending = entry!.release();
        }
        _turn++;
        final use = old.phase == _Phase.afterIdle ? null : entry;
        _state = _State(
          _Phase.admitting,
          entry:
              use ?? _Entry(_client, _logger, _streams, _letIn, _ending, _line!.formats, request?.queue ?? PlayQueue()),
          film: old.active,
          request: request,
          theirs: old.theirs,
        );
        _onStep(CastStep.starting);
        return;
      case _Event.admitted:
        _state = _State(
          old.request == null ? _Phase.prepared : _Phase.planning,
          entry: entry,
          film: film,
          request: old.request,
          theirs: old.theirs,
        );
        return;
      case _Event.sent:
        final next = loaded!;
        _line!.play(
          url: next.url,
          container: _mime(next.plan, next.item.mediaType == MediaType.audio),
          title: next.item.name ?? '',
          from: next.position,
          headers: {'Authorization': entry!.viewer.authorization},
        );
        film?.finish(_level);
        final previous = film?.position ?? (old.theirs || _queue.current != null ? next.position : null);
        old.request!.apply(entry.queue, next.item);
        _state = _State(_Phase.sent, entry: entry, film: next);
        next.sent(_queue.current!.id, () {
          if (identical(next, _film)) _change(_Event.timeout);
        }, previous: previous);
      case _Event.playing:
        if (!film!.started && film.state == FCastState.playing) {
          film.start(() => _level);
          if (old.request == null) {
            _state = _State(_Phase.playing, entry: entry, film: film, retry: old.retry);
            if (old.retry == null) _onStep(CastStep.ready);
          }
        }
      case _Event.refused:
        final retry = old.request;
        if (old.active != null) {
          _state = _State(film!.started ? _Phase.playing : _Phase.sent, entry: entry, film: film, retry: retry);
        } else {
          _state = _State(_Phase.ready, theirs: old.theirs, retry: retry);
          _ending = entry!.release();
        }
        _onTrouble(CastTrouble.refused);
      case _Event.idle:
        // Android can follow idle with an error, or the name of the film that ended.
        // Stop all its work immediately. Only that final classification waits.
        if (old.phase == _Phase.afterIdle) return;
        if (film == null || _line!.version == 4) {
          _change(_Event.stop);
          return;
        }
        final turn = ++_turn;
        film.detach();
        _state = _State(_Phase.afterIdle, entry: entry, film: film, retry: old.retry);
        _grace = Timer(const Duration(seconds: 1), () {
          if (turn == _turn) _change(_Event.stop);
        });
      case _Event.ended:
        if (film == null) return;
        _grace?.cancel();
        film.finish(_level, ended: true);
        if (old.request != null) {
          _state = _State(old.phase, entry: entry, request: old.request);
        } else if (_queue.next case final next? when old.retry == null) {
          _state = _State(_Phase.prepared, entry: entry);
          unawaited(_advance(next));
        } else {
          _state = _State(_Phase.ready, retry: old.retry);
          _ending = entry!.release();
        }
      case _Event.error ||
          _Event.timeout ||
          _Event.unused ||
          _Event.stop ||
          _Event.taken ||
          _Event.lost ||
          _Event.leave:
        _turn++;
        _grace?.cancel();
        final takeover = event == _Event.taken;
        final gone = event == _Event.lost || takeover && old.active != null;
        final close = gone || event == _Event.leave;
        final failed = event == _Event.error || event == _Event.timeout;
        if (event == _Event.timeout) _line!.stop();
        // The menu may still be fetching an album. Its delayed play belongs to the cancelled choice.
        final waiting = old.phase == _Phase.prepared || old.phase == _Phase.withdrawn;
        final phase = close
            ? _Phase.left
            : waiting && event != _Event.unused
            ? _Phase.withdrawn
            : _Phase.ready;
        _state = _State(phase, theirs: takeover || event == _Event.unused && old.theirs);
        film?.finish(_level);
        if (entry != null) _ending = entry.release();
        if (close) {
          _line?.cut();
          if (gone) {
            _onTrouble(CastTrouble.gone);
            _onProblem?.call(RemotePlayerProblem.gone);
          }
          _onTold = null;
          _onProblem = null;
          return;
        }
        if (failed) {
          _onTrouble(film?.started == true ? CastTrouble.stopped : CastTrouble.gaveUp);
        } else {
          _onStep(CastStep.ready);
        }
    }
    _tell(isStopped: _film == null && _state.request == null);
  }

  @override
  Future<void> launch() => _begin(null);

  /// The menu action has returned without starting anything (for example an empty album).
  void finishPreparation() {
    if (isPrepared || _state.phase == _Phase.withdrawn) _change(_Event.unused);
  }

  @override
  Future<void> play(
    List<BaseItemDto> items, {
    required int start,
    required Duration from,
    required TrackChoice tracks,
  }) => _begin(_Request(items, start, from, tracks));

  Future<void> _begin(_Request? request) async {
    if (isLeft || _state.phase == _Phase.withdrawn) throw _cancelledPlay;
    _change(_Event.ask, request: request);
    final turn = _turn;
    final entry = _state.entry!;
    final done = Completer<void>();
    entry.pending.add(done.future);
    _Film? prepared;
    try {
      await entry.ready;
      if (turn != _turn) throw _cancelledPlay;
      _change(_Event.admitted);
      if (request == null) return;
      prepared = await _prepare(entry, request, turn);
      if (turn != _turn) throw _cancelledPlay;
      _change(_Event.sent, loaded: prepared);
    } on Exception catch (error) {
      if (prepared != null) await entry.reports.abandon(prepared.plan);
      if (turn == _turn) {
        final declined = error is CastFailure && error.kind == CastFailureKind.declined;
        _change(declined ? _Event.unused : _Event.refused);
      }
      throw _cancelledPlay;
    } finally {
      entry.pending.remove(done.future);
      done.complete();
    }
  }

  Future<_Film> _prepare(_Entry entry, _Request request, int turn) async {
    final tracks = request.tracks;
    final protocols = _line!.formats?.protocols;
    if (protocols != null && protocols.isNotEmpty && !protocols.contains(entry.sender.server.scheme)) {
      throw const NoPlayableStream(null);
    }
    final chosen = request.item;
    final item = chosen.mediaSources.isNotEmpty || chosen.isTvChannel
        ? chosen
        : await entry.viewer.library.getItem(itemId: chosen.id!);
    if (turn != _turn) throw _cancelledPlay;
    final source = item.isTvChannel
        ? MediaSourceInfo.of(isInfiniteStream: true)
        : item.mediaSources.where((file) => file.id == tracks.sourceId).firstOrNull ??
              entry.planner.findVersion(item) ??
              item.mediaSources.firstOrNull;
    if (source == null || item.isRecordingNow) {
      throw const NoPlayableStream(null);
    }
    final audio = tracks.audioIndex ?? source.defaultAudioStreamIndex ?? source.audioStreams.firstOrNull?.index;
    final subtitle = tracks.subtitleIndex ?? source.defaultSubtitleStreamIndex ?? noSubtitles;
    final otherSound = audio != null && audio != source.audioStreams.firstOrNull?.index;
    final plan = await entry.planner.plan(
      PlaybackRequest(
        itemId: item.id!,
        source: source,
        kind: item.mediaType ?? MediaType.video,
        audioIndex: audio,
        subtitleIndex: subtitle,
        maxBitrate: entry.sender.bitrate,
        delivery: item.isTvChannel || otherSound || subtitle >= 0 ? Delivery.repackaged : Delivery.original,
        areSubtitlesDrawnIn: true,
      ),
    );

    if (plan.method != PlayMethod.directPlay && !_canConvert(audio: item.mediaType == MediaType.audio)) {
      await entry.reports.abandon(plan);
      throw const NoPlayableStream(null);
    }
    return _Film(
      item,
      plan,
      _stream(entry.sender, plan.uri).toString(),
      TrackChoice(sourceId: plan.source.id, audioIndex: audio, subtitleIndex: subtitle),
      item.isTvChannel ? Duration.zero : request.from,
      item.isTvChannel ? null : plan.source.runTimeTicks?.ticks ?? source.runTimeTicks?.ticks ?? item.runtime,
      entry.reports,
    );
  }

  Uri _stream(CastSender sender, Uri uri) {
    final parameters = {...uri.queryParametersAll}
      ..removeWhere((key, _) => const ['apikey', 'api_key', 'access_token'].contains(key.toLowerCase()));
    return sender.server.replace(
      path: uri.path,
      queryParameters: {...parameters, if (_line!.version == 1) 'ApiKey': sender.token},
    );
  }

  static String _mime(PlaybackPlan plan, bool audio) {
    if (plan.method != PlayMethod.directPlay) {
      return 'application/vnd.apple.mpegurl';
    }
    return switch (plan.source.container?.split(',').first.toLowerCase()) {
      'mp3' => 'audio/mpeg',
      'flac' => 'audio/flac',
      'mkv' => 'video/x-matroska',
      'webm' => 'video/webm',
      _ => audio ? 'audio/mp4' : 'video/mp4',
    };
  }

  void _hear(FCastUpdate update) {
    if (isLeft) return;
    _volume = update.volume ?? _volume;
    final state = update.state;
    final film = _state.film;
    if (update.stopped) return _change(_Event.stop);
    if (update.failed) return _change(_Event.error);
    if (state == FCastState.ended) {
      // A state heard before this end cannot go with a clock heard after it.
      film?._early = null;
      if (film != null && film.started && (update.endedUrl == null || update.endedUrl == film.url)) {
        _change(_Event.ended);
      }
      return;
    }
    if (state == FCastState.idle) return _change(_Event.idle);
    if (update.url != null && update.url != film?.url || _film == null && !isTheirs && _busy(state)) {
      return _change(_Event.taken);
    }
    if (_film == null) {
      _tell();
      return;
    }
    if (!film!.accept(update, _line!.version)) {
      if (update.volume != null) _tell();
      return;
    }
    if (!film.item.isTvChannel && update.duration != null && update.duration! > Duration.zero) {
      film.length = update.duration;
    }
    film.position = update.position ?? film.position;
    if (film.started &&
        _line!.version < 3 &&
        state == FCastState.paused &&
        film.canSeek &&
        film.length! > Duration.zero &&
        update.position != null &&
        update.position! >= film.length!) {
      return _change(_Event.ended);
    }
    _change(_Event.playing);
  }

  Future<void> _advance(QueueEntry next) async {
    try {
      await _move(next);
    } on RemoteLinkFailed {
      // The refusal and the place to try again were published together.
    }
  }

  @override
  Future<void> add(List<BaseItemDto> items, {required bool isNext}) async {
    final pending = _state.request;
    if (pending?.replacement case final list?) {
      list.insertAll(isNext ? pending!.index + 1 : list.length, items);
    } else if (_film != null || pending != null) {
      final queue = _state.entry!.queue;
      isNext ? queue.addNext(items) : queue.add(items);
    } else {
      return play(items, start: 0, from: Duration.zero, tracks: const TrackChoice());
    }
    _tell();
  }

  Future<void> _move(QueueEntry entry, {TrackChoice tracks = const TrackChoice(), Duration from = Duration.zero}) =>
      _begin(_Request.move(_state.entry!.queue, entry, from, tracks));

  @override
  Future<void> control(PlaystateCommand command) async {
    switch (command) {
      case PlaystateCommand.pause:
        _line!.pause();
      case PlaystateCommand.unpause:
        _line!.resume();
      case PlaystateCommand.stop:
        if (_film != null) _line!.stop();
        _change(isTheirs ? _Event.taken : _Event.stop);
        await _ending;
      case PlaystateCommand.nextTrack when _queue.next != null:
        await _move(_queue.next!);
      case PlaystateCommand.previousTrack when _queue.before != null:
        await _move(_queue.before!);
      default:
        return;
    }
  }

  @override
  Future<void> seekTo(Duration position) async {
    if (_canSeek) {
      _line!.seek(position);
      _film!.position = position;
      _tell();
    }
  }

  @override
  Future<void> obey(GeneralCommandType command, Map<String, Object> arguments) async {
    switch (command) {
      case GeneralCommandType.setVolume || GeneralCommandType.mute || GeneralCommandType.unmute:
        if (_volume > 0) {
          _audible = _volume;
        }
        _volume = switch (command) {
          GeneralCommandType.mute => 0,
          GeneralCommandType.unmute => _audible,
          _ => (arguments['Volume']! as int) / PlaybackVolume.highest,
        };
        _line!.setVolume(_volume);
        _tell();
      case GeneralCommandType.setSubtitleStreamIndex || GeneralCommandType.setAudioStreamIndex:
        if (_canChangeTracks) {
          final index = arguments['Index']! as int;
          final sound = command == GeneralCommandType.setAudioStreamIndex;
          await _move(
            _queue.current!,
            from: _film!.position,
            tracks: TrackChoice(
              sourceId: _film!.tracks.sourceId,
              audioIndex: sound ? index : _film!.tracks.audioIndex,
              subtitleIndex: sound ? _film!.tracks.subtitleIndex : index,
            ),
          );
        }
      default:
        return;
    }
  }

  @override
  Future<void> rest() async {}
  @override
  void wake() => _tell();
  @override
  void close() => unawaited(leave());
  @override
  Future<void> leave() {
    _change(_Event.leave);
    return _ending;
  }
}

PlaybackCapabilities _profile(FCastFormats? formats) {
  final containers = formats?.containers ?? {'mp4'};
  final video = formats?.video ?? {'h264'};
  final audio = formats?.audio ?? {'aac', 'mp3'};
  return PlaybackCapabilities(
    containers: [
      for (final kind in ['mp4', 'mkv', 'webm'])
        if (containers.contains(kind)) kind,
    ],
    video: [
      if (video.contains('h264'))
        const VideoSupport(codec: 'h264', maxWidth: 1920, maxHeight: 1080, maxLevel: 41, isInterlacedShown: false),
      for (final codec in ['h265', 'vp9', 'av1'])
        if (video.contains(codec)) VideoSupport(codec: codec == 'h265' ? 'hevc' : codec),
    ],
    audioContainers: [
      if (audio.contains('mp3')) 'mp3',
      if (audio.contains('aac')) 'm4a',
      if (audio.contains('flac')) 'flac',
    ],
    audioCodecs: [
      for (final codec in ['aac', 'mp3', 'flac', 'opus', 'vorbis'])
        if (audio.contains(codec)) codec,
    ],
    maxAudioChannels: 2,
    segmentFormat: SegmentFormat.ts,
    segmentVideoCodecs: const ['h264'],
    segmentAudioCodecs: const ['aac'],
    picksSound: false,
  );
}
