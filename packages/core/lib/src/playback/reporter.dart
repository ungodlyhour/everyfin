import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/item_facts.dart';
import '../library/library_change.dart';
import '../observable.dart';
import '../ports.dart';
import 'planner.dart';
import 'play_queue.dart';
import 'player.dart';

/// What gives a channel back.
enum _WayBack {
  /// The report of its end, because the server knows that it is here.
  report,

  /// Its number, because the server does not know that.
  number,

  /// The end of its conversion. The server ends that by itself after a silence, such as that of a device that slept, and may
  /// have done so by now. Given back in another way as well, the channel would be taken away from someone else.
  conversion,
}

class PlaybackSnapshot {
  const PlaybackSnapshot({
    required this.itemId,
    required this.plan,
    required this.position,
    required this.isPaused,
    required this.audioIndex,
    required this.subtitleIndex,
    this.marks,
    this.entryId,
    this.canSeek = true,
    this.isAtEnd = false,
    this.isLeftEarly = false,
    this.volume = const PlaybackVolume(),
  });

  final String itemId;

  /// What the server had noted of it before it was played. Null when that cannot be put back.
  final UserItemDataDto? marks;

  /// Its place in the queue.
  final String? entryId;
  final PlaybackPlan plan;
  final Duration position;
  final bool isPaused;
  final int? audioIndex;
  final int? subtitleIndex;
  final bool canSeek;
  final PlaybackVolume volume;

  /// Watched to the end, or what is left of it was passed over.
  final bool isAtEnd;

  /// Stopped before the end of a video whose length the server does not know yet.
  final bool isLeftEarly;
}

/// Tells the server what is playing. Reports go out in order, and a failed one
/// never disturbs playback. `stop` and `abandon` also end the server's conversion.
///
/// While [isUnnoted], the server hears only what it takes to go on, and to have back what it opened.
class PlaybackReporter {
  PlaybackReporter({
    required JellyfinClient client,
    required Logger logger,
    required PlayQueue queue,
    void Function(LibraryChange change)? onStopped,
    DateTime Function() now = DateTime.now,
  }) : _client = client,
       _logger = logger,
       _queue = queue,
       _onStopped = onStopped,
       _now = now;

  final JellyfinClient _client;
  final Logger _logger;
  final PlayQueue _queue;

  /// Goes on while the device sleeps.
  final DateTime Function() _now;

  /// Hears what the server has noted something about.
  final void Function(LibraryChange change)? _onStopped;

  /// Whether nobody is to know what is played.
  final isUnnoted = Observable(false);

  /// Whether the server shows what plays now.
  bool _isTold = false;

  /// The last it noted of the title that is on, also while the stream of that is closed for a while.
  PlaybackSnapshot? _noted;

  /// The channel that the server knows to be open here.
  PlaybackPlan? _claimed;

  /// Whether the end of the session gives that back.
  bool _isInSession = false;

  /// When the server last heard that it plays, which keeps its conversion going. Null until then.
  DateTime? _heardAt;

  /// Whether the server heard nothing for so long that it may have ended the conversion.
  bool _wasSilent = false;

  /// The queue can be long, so it is sent only when it has changed.
  List<QueueEntry>? _sentEntries;
  Future<void> _last = Future.value();

  /// Completes when nothing is left to tell the server, also when it did not listen.
  Future<void> get isDone => _last;

  /// Says whose channel this is as soon as it is open, and names no title. From then on the server takes it back by itself
  /// when it no longer hears of this app. Before, it keeps the channel open for whoever ends without a word.
  Future<void> claim(PlaybackPlan plan) async {
    if (plan.isChannel) {
      await _add(() => _claim(plan));
    }
  }

  Future<void> _claim(PlaybackPlan plan) async {
    _claimed = plan;
    _isInSession = true;
    _heardAt = null;
    _wasSilent = false;
    try {
      await _reportOpen(plan.channel);
    } on ServerUnreachable catch (error) {
      // Otherwise the server may know, and must not be told in another way that the channel is free.
      _claimed = error.wasHeard ? plan : null;
      rethrow;
    }
  }

  /// For what the server did not hear when the channel opened.
  Future<void> _catchUp(PlaybackPlan plan) async {
    if (plan.isChannel) {
      await (plan == _claimed ? null : _claim(plan));
      await _leaveToConversion(plan);
    }
  }

  /// The player asks for what [plan] offers from now on.
  Future<void> handOver(PlaybackPlan plan) => _add(() => _leaveToConversion(plan));

  /// The end of a conversion gives the channel back. The end of the session would as well, as long as that has the channel,
  /// and the second time it would be that of someone else, such as a recording.
  Future<void> _leaveToConversion(PlaybackPlan plan) async {
    if (plan == _claimed && plan.channel!.isConverted && _isInSession) {
      await _reportOpen(null);
      _isInSession = false;
    }
  }

  /// Of anything that moves the server reports on by itself, and would never notice that nobody is there.
  Future<void> _reportOpen(OpenChannel? channel) => _client.session.reportPlaybackProgress(
    body: PlaybackProgressInfo.of(
      liveStreamId: channel?.liveStreamId,
      playSessionId: channel?.playSessionId,
      isPaused: true,
    ),
  );

  Future<void> start(PlaybackSnapshot snapshot) => _tell(snapshot);

  Future<void> progress(PlaybackSnapshot snapshot) => _tell(snapshot);

  Future<void> _tell(PlaybackSnapshot snapshot) {
    unawaited(_add(() => _catchUp(snapshot.plan)));
    return _enqueue(
      noted: () async {
        _noted = snapshot;
        final facts = _mapProgress(snapshot);
        final isFirst = !_isTold;
        _isTold = true;
        await _keepAlive(
          () => isFirst
              ? _client.session.reportPlaybackStart(body: PlaybackStartInfo(facts.json))
              : _client.session.reportPlaybackProgress(body: facts),
        );
      },
      unnoted: () async {
        await _withdraw();
        await _keepGoing(snapshot.plan);
      },
    );
  }

  /// A film's conversion ends once it is [closed], because the player would only ask for more of it.
  Future<void> stop(PlaybackSnapshot snapshot, {Future<void>? closed}) => _enqueue(
    noted: () async {
      _isTold = false;
      final PlaybackSnapshot(:plan) = snapshot;
      final way = _drop(plan);
      // While there is something to end, a report that names it is only answered after the files are deleted.
      if (plan.isShared) {
        await _endBefore(plan, way);
      }
      try {
        final stop = _mapStop(snapshot, way);
        await (plan.isChannel ? _reportStopped(stop) : _reportPlace(stop));
        if (plan.channel case final OpenChannel channel when way == _WayBack.number) {
          await _closeUnclaimed(channel);
        }
        if (snapshot.isLeftEarly) {
          await _undoPlayed(snapshot.itemId);
        }
        if (snapshot.isAtEnd) {
          await _markVersion(snapshot);
        }
        _onStopped?.call(_describe(snapshot));
      } finally {
        // The place in a film goes first, because the app may be about to disappear.
        if (!plan.isChannel) {
          await closed;
          await _endConversion(plan);
        }
      }
    },
    unnoted: () async {
      try {
        await _withdraw();
      } finally {
        await closed;
        await _giveBack(snapshot.plan);
      }
    },
  );

  Future<void> _reportStopped(PlaybackStopInfo stop) => _client.session.reportPlaybackStopped(body: stop);

  /// Without this the server keeps the place of the last progress report, also of what was watched to the end. To say it
  /// twice changes nothing, which is not so for a channel. Much later somebody may have gone on with it elsewhere.
  Future<void> _reportPlace(PlaybackStopInfo stop) async {
    final since = Stopwatch()..start();
    for (final delay in stopRetryDelays) {
      try {
        return await _reportStopped(stop);
      } on ApiException catch (error) {
        final isRefused = error is RequestRejected && !error.isServerError;
        if (isRefused || since.elapsed > stopRetryLimit) {
          rethrow;
        }

        _logger.debug('The server did not hear where it stopped: $error');
        await Future<void>.delayed(delay);
      }
    }
    await _reportStopped(stop);
  }

  /// For when nobody is to know any more what is on, and nothing is open that is reported anyway.
  Future<void> withdraw() => _enqueue(noted: () async {}, unnoted: _withdraw);

  /// The title is over. What was noted of it until now stays, unless someone went on to [place] while nothing was open.
  Future<void> end({Duration? place, bool isAtEnd = false}) => _enqueue(
    noted: () async {
      final noted = _noted;
      _noted = null;
      if (noted == null || place == null) {
        return;
      }

      final PlaybackSnapshot(:itemId, :entryId, :plan) = noted;
      await _reportPlace(
        PlaybackStopInfo.of(
          itemId: itemId,
          playlistItemId: entryId,
          mediaSourceId: plan.source.id,
          positionTicks: place.inTicks,
        ),
      );
      if (isAtEnd) {
        await _markVersion(noted);
      }
      _onStopped?.call(_describe(noted));
    },
    unnoted: () async {
      try {
        await _withdraw();
      } finally {
        _noted = null;
      }
    },
  );

  /// A row to go on from can hold a film by the version that was watched.
  static LibraryChange _describe(PlaybackSnapshot snapshot) =>
      LibraryChange.marked({snapshot.itemId, ?snapshot.plan.source.id, ?snapshot.marks?.key});

  /// Before version 12 the server notes the end for the title alone. Each version has marks of its own all the same, also
  /// from apps that play it by itself, and its page shows those.
  Future<void> _markVersion(PlaybackSnapshot snapshot) async {
    final id = snapshot.plan.source.id;
    if (id == null || id == snapshot.itemId || snapshot.plan.isChannel) {
      return;
    }

    try {
      final version = await _client.library.getItem(itemId: id);
      if (!version.isPlayed || version.resumePosition > Duration.zero) {
        await _client.userData.markPlayedItem(itemId: id);
      }
    } on ApiException catch (error) {
      _logger.debug('The version that was watched has no marks: $error');
    }
  }

  /// The server takes any video without a length for watched as soon as it stops.
  Future<void> _undoPlayed(String itemId) async {
    final item = await _client.library.getItem(itemId: itemId);
    if (item.isPlayed) {
      await _client.userData.markUnplayedItem(itemId: itemId);
    }
  }

  /// For a video that never started, so that there is nothing to note.
  Future<void> abandon(PlaybackPlan plan, {Future<void>? closed}) => _add(() async {
    await closed;
    await _giveBack(plan);
  });

  /// For a video that was given back before the server had begun to convert it, or before the player was closed. The
  /// channel is not given back again, because the server counts that, and would take it away from someone else.
  Future<void> endLate(PlaybackPlan plan) => _add(() => _endConversion(plan));

  /// Leaves the server as if this had never been played. Without the numbers of the stream it goes on handing it out.
  Future<void> _withdraw() async {
    final noted = _noted;
    if (noted == null) {
      return;
    }

    if (_isTold) {
      await _client.session.reportPlaybackStopped(body: PlaybackStopInfo.of(itemId: noted.itemId, failed: true));
      _isTold = false;
      if (_claimed case PlaybackPlan(channel: final OpenChannel channel) when !channel.isConverted) {
        await _reportOpen(channel);
      }
    }
    if (noted.marks case final UserItemDataDto marks) {
      await _putBack(noted.itemId, marks);
    }
    _noted = null;
    _onStopped?.call(_describe(noted));
  }

  Future<void> _putBack(String itemId, UserItemDataDto marks) async {
    if (marks.lastPlayedDate == null) {
      // Nothing else makes the server forget the day.
      await _client.userData.markUnplayedItem(itemId: itemId);
    }
    await _client.userData.updateItemUserData(
      itemId: itemId,
      body: UpdateUserItemDataDto.of(
        playbackPositionTicks: marks.playbackPositionTicks ?? 0,
        playCount: marks.playCount ?? 0,
        played: marks.played ?? false,
        lastPlayedDate: marks.lastPlayedDate,
      ),
    );
  }

  /// The server ends a conversion that it has heard nothing of for a minute, as it does while a video is paused.
  Future<void> _keepGoing(PlaybackPlan plan) async {
    if (plan.method != PlayMethod.directPlay) {
      await _keepAlive(() => _client.session.pingPlaybackSession(playSessionId: plan.playSessionId));
    }
  }

  /// The server hears of it at the earliest when that is sent. Once it may have ended the conversion, no report brings that
  /// back.
  Future<void> _keepAlive(Future<void> Function() report) async {
    final sentAt = _now();
    _heardAt ??= sentAt;
    await report();
    _wasSilent = _isSilentAt(sentAt);
    _heardAt = sentAt;
  }

  bool _isSilentAt(DateTime moment) =>
      _wasSilent || (_heardAt != null && moment.difference(_heardAt!) >= heardConversionLimit);

  /// Names no title, because the server writes down whose end it hears of. The report of a stop only gives back a
  /// channel that the server knows to be open here, and is the only way to give that back: closed without it, the server
  /// would take it back a second time, from someone else.
  Future<void> _giveBack(PlaybackPlan plan) async {
    final way = _drop(plan);
    final PlaybackPlan(:channel, :isShared, :playSessionId) = plan;
    if (channel == null) {
      return _endConversion(plan);
    }

    switch (way) {
      case _WayBack.report:
        await (isShared ? _endBefore(plan, way) : null);
        // Otherwise the report ends the conversion as well.
        await _reportEnd(channel, playSessionId: isShared ? null : playSessionId);
      case _WayBack.number:
        await _endConversion(plan);
        await _closeUnclaimed(channel);
      case _WayBack.conversion:
        break;
    }
  }

  /// Ends the conversion of a channel before that goes back, because it hangs once nothing comes any more. Nobody gives the
  /// channel back when the app ends in between, unless its session has it.
  Future<void> _endBefore(PlaybackPlan plan, _WayBack way) async {
    if (way == _WayBack.conversion) {
      return;
    }

    final channel = plan.channel!;
    final ending = _endConversion(plan);
    if (way == _WayBack.report && channel.isConverted) {
      await _lendToSession(channel, until: ending);
    }
    await ending;
  }

  Future<void> _lendToSession(OpenChannel channel, {required Future<void> until}) async {
    final isLong = until.then((_) => false).timeout(sessionLoanLimit, onTimeout: () => true);
    try {
      await _reportOpen(channel);
      if (await isLong) {
        await _reportOpen(null);
      }
    } on ApiException catch (error) {
      _logger.debug('The session does not have the channel: $error');
    }
  }

  _WayBack _drop(PlaybackPlan plan) {
    if (plan != _claimed) {
      return _WayBack.number;
    }

    _claimed = null;
    final channel = plan.channel!;
    if (!channel.isConverted || !_isSilentAt(_now())) {
      return _WayBack.report;
    }

    return _WayBack.conversion;
  }

  Future<void> _endConversion(PlaybackPlan plan) async {
    if (plan.method == PlayMethod.directPlay) {
      return;
    }

    final PlaybackPlan(:playSessionId) = plan;
    try {
      // Whoever sends a channel may allow one line, and needs a moment to notice that this one is free. The report is
      // answered two seconds later, once the files are deleted.
      await (plan.isChannel && !plan.isShared
          ? _client.session.reportPlaybackStopped(body: PlaybackStopInfo.of(playSessionId: playSessionId, failed: true))
          : _endEncoding(playSessionId));
    } on ApiException catch (error) {
      // A minute after the last news of it the server ends it by itself.
      _logger.debug('Conversion not ended: $error');
    }
  }

  /// Answered before the files are deleted.
  Future<void> _endEncoding(String? playSessionId) => _client.send(
    'DELETE',
    '/Videos/ActiveEncodings',
    query: {'deviceId': _client.identity.deviceId, 'playSessionId': playSessionId},
  );

  /// Gives back what the server knows to be open here, and nothing else.
  Future<void> _reportEnd(OpenChannel channel, {String? playSessionId}) => _client.session.reportPlaybackStopped(
    body: PlaybackStopInfo.of(liveStreamId: channel.liveStreamId, playSessionId: playSessionId, failed: true),
  );

  /// A report of its end would do nothing while someone else has it, because the server does not know that it is here.
  Future<void> _closeUnclaimed(OpenChannel channel) =>
      _client.mediaInfo.closeLiveStream(liveStreamId: channel.liveStreamId);

  PlaybackStopInfo _mapStop(PlaybackSnapshot snapshot, _WayBack way) => PlaybackStopInfo.of(
    itemId: snapshot.itemId,
    playlistItemId: snapshot.entryId,
    mediaSourceId: snapshot.plan.source.id,
    liveStreamId: way == _WayBack.report ? snapshot.plan.source.liveStreamId : null,
    // The conversion of a film ends afterwards.
    playSessionId: snapshot.plan.isChannel && way != _WayBack.conversion ? snapshot.plan.playSessionId : null,
    positionTicks: snapshot.position.inTicks,
  );

  /// What the end of the session is to give back.
  String? _findInSession(PlaybackPlan plan) =>
      plan == _claimed && plan.channel?.isConverted == false ? plan.source.liveStreamId : null;

  /// Start and progress reports carry the same facts.
  PlaybackProgressInfo _mapProgress(PlaybackSnapshot snapshot) {
    final queue = _queue.state.value;
    final isNewQueue = !queue.hasEntries(_sentEntries);
    _sentEntries = queue.entries;
    return PlaybackProgressInfo.of(
      itemId: snapshot.itemId,
      playlistItemId: snapshot.entryId,
      mediaSourceId: snapshot.plan.source.id,
      liveStreamId: _findInSession(snapshot.plan),
      playSessionId: snapshot.plan.playSessionId,
      playMethod: snapshot.plan.method,
      positionTicks: snapshot.position.inTicks,
      audioStreamIndex: snapshot.audioIndex,
      // The server remembers this for the next episode, but only when it is told.
      subtitleStreamIndex: snapshot.subtitleIndex ?? noSubtitles,
      isPaused: snapshot.isPaused,
      canSeek: snapshot.canSeek,
      volumeLevel: snapshot.volume.level,
      isMuted: snapshot.volume.isMuted,
      repeatMode: queue.repeat,
      playbackOrder: queue.order,
      nowPlayingQueue: isNewQueue
          ? [for (final entry in queue.entries) QueueItem.of(id: entry.item.id, playlistItemId: entry.id)]
          : null,
    );
  }

  /// What holds is what someone wanted when it happened, even when the server hears of it later.
  Future<void> _enqueue({required Future<void> Function() noted, required Future<void> Function() unnoted}) =>
      _add(isUnnoted.value ? unnoted : noted);

  Future<void> _add(Future<void> Function() report) => _last = _last
      .then((_) => report())
      .onError<Exception>((error, stack) => _logger.error('Playback report failed', error, stack));
}
