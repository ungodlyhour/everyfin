import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/item_facts.dart';
import '../library/library_change.dart';
import '../observable.dart';
import '../ports.dart';
import 'planner.dart';
import 'play_queue.dart';
import 'player.dart';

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
  }) : _client = client,
       _logger = logger,
       _queue = queue,
       _onStopped = onStopped;

  final JellyfinClient _client;
  final Logger _logger;
  final PlayQueue _queue;

  /// Hears what the server has noted something about.
  final void Function(LibraryChange change)? _onStopped;

  /// Whether nobody is to know what is played.
  final isUnnoted = Observable(false);

  /// Whether the server shows what plays now.
  bool _isTold = false;

  /// The last it noted of the title that is on, also while the stream of that is closed for a while.
  PlaybackSnapshot? _noted;

  /// The queue can be long, so it is sent only when it has changed.
  List<QueueEntry>? _sentEntries;
  Future<void> _last = Future.value();

  /// Completes when nothing is left to tell the server, also when it did not listen.
  Future<void> get isDone => _last;

  Future<void> start(PlaybackSnapshot snapshot) => _tell(snapshot);

  Future<void> progress(PlaybackSnapshot snapshot) => _tell(snapshot);

  Future<void> _tell(PlaybackSnapshot snapshot) => _enqueue(
    noted: () async {
      _noted = snapshot;
      final facts = _mapProgress(snapshot);
      if (_isTold) {
        return _client.session.reportPlaybackProgress(body: facts);
      }

      _isTold = true;
      await _client.session.reportPlaybackStart(body: PlaybackStartInfo(facts.json));
    },
    unnoted: () async {
      await _withdraw();
      await _keepGoing(snapshot.plan);
    },
  );

  /// A film's conversion ends once it is [closed], because the player would only ask for more of it.
  Future<void> stop(PlaybackSnapshot snapshot, {Future<void>? closed}) => _enqueue(
    noted: () async {
      _isTold = false;
      final PlaybackSnapshot(:plan) = snapshot;
      // While there is something to end, a report that names it is only answered after the files are deleted.
      if (plan.isShared) {
        await _endConversion(plan);
      }
      try {
        await (plan.isChannel ? _reportStopped(_mapStop(snapshot)) : _reportPlace(_mapStop(snapshot)));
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
      await _client.session.pingPlaybackSession(playSessionId: plan.playSessionId);
    }
  }

  /// Names no title, because the server writes down whose end it hears of. The report of a stop only gives back a
  /// channel whose start was reported too.
  Future<void> _giveBack(PlaybackPlan plan) async {
    await _endConversion(plan);
    if (plan.source.liveStreamId case final String tuner) {
      await _client.mediaInfo.closeLiveStream(liveStreamId: tuner);
    }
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
          : _client.send(
              'DELETE',
              '/Videos/ActiveEncodings',
              query: {'deviceId': _client.identity.deviceId, 'playSessionId': playSessionId},
            ));
    } on ApiException catch (error) {
      // A minute after the last news of it the server ends it by itself.
      _logger.debug('Conversion not ended: $error');
    }
  }

  PlaybackStopInfo _mapStop(PlaybackSnapshot snapshot) => PlaybackStopInfo.of(
    itemId: snapshot.itemId,
    playlistItemId: snapshot.entryId,
    mediaSourceId: snapshot.plan.source.id,
    liveStreamId: snapshot.plan.source.liveStreamId,
    // The conversion of a film ends afterwards.
    playSessionId: snapshot.plan.isChannel ? snapshot.plan.playSessionId : null,
    positionTicks: snapshot.position.inTicks,
  );

  /// Start and progress reports carry the same facts.
  PlaybackProgressInfo _mapProgress(PlaybackSnapshot snapshot) {
    final queue = _queue.state.value;
    final isNewQueue = !queue.hasEntries(_sentEntries);
    _sentEntries = queue.entries;
    return PlaybackProgressInfo.of(
      itemId: snapshot.itemId,
      playlistItemId: snapshot.entryId,
      mediaSourceId: snapshot.plan.source.id,
      liveStreamId: snapshot.plan.source.liveStreamId,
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
