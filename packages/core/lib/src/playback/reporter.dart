import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/item_facts.dart';
import '../library/library_change.dart';
import '../observable.dart';
import '../open_question.dart';
import '../ports.dart';
import 'channel_seats.dart';
import 'elsewhere.dart';
import 'kept_channel.dart';
import 'open_streams.dart';
import 'planner.dart';
import 'play_queue.dart';
import 'player.dart';

/// What gives a channel back.
enum _WayBack {
  /// The report of its end, because the server knows that it is here.
  report,

  /// The same report alone, which ends the conversion as well. The server does both also when the app has ended by then, but
  /// takes longer. When it does not hear of that, the end of the conversion gives the channel back.
  goodbye,

  /// Its number, because the server does not know that.
  number,

  /// The end of its conversion. The server ends that by itself after a silence, such as that of a device that slept, and may
  /// have done so by now. Given back in another way as well, the channel would be taken away from someone else.
  conversion;

  /// Whether the server has the channel back also when the app does nothing more.
  bool get isLeftToServer => this == goodbye || this == conversion;

  bool get isByReport => this == report || this == goodbye;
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
    this.isOverElsewhere = false,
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

  /// Watched to the end on another device. The server knows better than this one where that left it.
  final bool isOverElsewhere;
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
    OpenStreams? streams,
    KeptChannel? kept,
    ChannelSeats? seats,
    void Function(LibraryChange change)? onStopped,
    DateTime Function() now = DateTime.now,
  }) : _client = client,
       _logger = logger,
       _queue = queue,
       _streams = streams ?? OpenStreams(),
       _kept = kept,
       _seats = seats,
       _onStopped = onStopped,
       _now = now;

  final JellyfinClient _client;
  final Logger _logger;
  final PlayQueue _queue;

  final OpenStreams _streams;

  /// Null where nothing outlives the app.
  final KeptChannel? _kept;

  /// Null where no other copy of the app can be open.
  final ChannelSeats? _seats;

  /// As whom the server has the channel that is claimed. That is this device, unless another copy of the app has a channel too.
  late JellyfinClient _viewer = _client;
  bool get _isSeated => _viewer != _client;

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

  /// The last place in this title that the server took. When it begins the server takes none.
  Duration? _told;

  /// Where the server knows somebody to be in the title that is on. Null as long as it has heard of no place.
  Duration? get toldPlace => _told;

  /// The furthest that it took of this title from here. From some place on it calls a title seen, and that stays so for
  /// somebody who goes back from there.
  Duration get furthestTold => _furthest;
  Duration _furthest = Duration.zero;

  /// Goes up with every start that the server took, which counts each of them.
  int get starts => _starts;
  int _starts = 0;

  void _noteTold(Duration place) {
    _told = place;
    _furthest = place > _furthest ? place : _furthest;
  }

  /// The server has [place] from another device, and it waits here from now on as well.
  void takePlace(Duration place) {
    _told = place;
    _isForgotten = false;
  }

  /// What may have been watched on another device without anybody here knowing. Null where nobody finds that out.
  ///
  /// The server takes every place that it hears of for the newest. So while this is open, it hears nothing of a title that
  /// only waits here, except what keeps its conversion going.
  OpenQuestion? elsewhere;

  /// Whether the server hears nothing of what waits here until that goes on, see [giveWay] and [forget].
  bool get isAside => _isOnElsewhere || _isForgotten;
  bool get isForgotten => _isForgotten;
  bool _isOnElsewhere = false;
  bool _isForgotten = false;

  /// Goes up with every report of something that plays, and [_restedAt] is how far that was when the server last heard that
  /// it waits.
  int _moves = 0;
  int _restedAt = 0;

  /// Goes up with every stop that is asked for.
  int _stops = 0;

  /// The last that the server took, where that was of something that plays and has a place. Where nothing more comes, it notes
  /// that place again after a while, or one that it has counted on to since.
  LeftPlaying? get leftPlaying => _leftPlaying;
  LeftPlaying? _leftPlaying;
  bool get _isResting => _moves == _restedAt;
  bool get _isHeld => _isResting && (isAside || (elsewhere?.isOpen ?? false));

  /// The channel that the server knows to be open here.
  PlaybackPlan? _claimed;

  /// Whether the end of the session gives that back.
  bool _isInSession = false;

  /// When the server last heard that it plays, which keeps its conversion going. At first when that began, and null before.
  DateTime? _heardAt;

  /// Whether the server heard nothing for so long that it may have ended the conversion.
  bool _wasSilent = false;

  /// Whether a channel waits for what the last start has left.
  bool _isClaiming = false;

  /// The queue can be long, so it is sent only when it has changed.
  List<QueueEntry>? _sentEntries;
  Future<void> _last = Future.value();

  /// Completes when nothing is left to tell the server, also when it did not listen.
  Future<void> get isDone => _last;

  /// Says whose channel this is as soon as it is open, and names no title. From then on the server takes it back by itself
  /// when it no longer hears of this app. Before, it keeps the channel open for whoever ends without a word.
  Future<void> claim(PlaybackPlan plan) async {
    if (plan.channel case final OpenChannel channel) {
      _isClaiming = true;
      // The server would take what is left of the same channel for this one.
      unawaited(returnLeft(isIdle: () => false));
      await _add(() {
        _isClaiming = false;
        // The server did not say what became of it.
        if (_kept?.readLeft() case final OpenChannel left when left.isConverted) {
          _leaveToServer(left);
        }
        _kept?.keep(channel);
        return _claim(plan);
      });
    }
  }

  Future<void> _claim(PlaybackPlan plan) async {
    final channel = plan.channel!;
    if (_findLeft(channel) != null) {
      return;
    }

    final seat = switch (_seats) {
      final ChannelSeats seats when channel.isConverted => await seats.take(),
      _ => 1,
    };
    _viewer = seat == 1 ? _client : _client.on('${_client.identity.deviceId}-$seat');
    _claimed = plan;
    _isInSession = true;
    _heardAt = null;
    _wasSilent = false;
    try {
      await _reportOpen(channel);
    } on ServerUnreachable catch (error) {
      // Otherwise the server may know, and must not be told in another way that the channel is free.
      if (!error.wasHeard) {
        _claimed = null;
        _seats?.free();
      }
      rethrow;
    }
  }

  /// For what the server did not hear when the channel opened.
  Future<void> _catchUp(PlaybackPlan plan) async {
    if (plan.isChannel) {
      await (plan == _claimed ? null : _claim(plan));
      await _leaveToConversion(plan, since: _now());
    }
  }

  /// The player asks for what [plan] offers from now on, also when the server hears of it later.
  Future<void> handOver(PlaybackPlan plan) {
    final now = _now();
    return _add(() => _leaveToConversion(plan, since: now));
  }

  /// The first picture of a channel can take long. From outside that looks like a device that sleeps, during which the server
  /// ends the conversion, so it hears of whoever still waits.
  Future<void> wait(PlaybackPlan plan) => _add(() async => plan.isChannel ? await _keepGoing(plan) : null);

  /// The end of a conversion gives the channel back. The end of the session would as well, as long as that has the channel,
  /// and the second time it would be that of someone else, such as a recording.
  Future<void> _leaveToConversion(PlaybackPlan plan, {required DateTime since}) async {
    if (plan == _claimed && plan.channel!.isConverted && _isInSession) {
      _heardAt ??= since;
      await _reportOpen(null);
      _isInSession = false;
    }
  }

  /// Of anything that moves the server reports on by itself, and would never notice that nobody is there.
  Future<void> _reportOpen(OpenChannel? channel) => _viewer.session.reportPlaybackProgress(
    body: PlaybackProgressInfo.of(
      liveStreamId: channel?.liveStreamId,
      playSessionId: channel?.playSessionId,
      isPaused: true,
    ),
  );

  /// Gives back the channel that was open here when the app last ended without a word. The server does that by itself when
  /// it notices the end, but not when this app has the same channel open again before: then it takes the two for one.
  ///
  /// Given back once more than it was opened, the channel is taken away from someone else. So this happens only when the
  /// server is sure to count this device still. It [isIdle] while this run of the app has nothing converted.
  Future<void> returnLeft({required bool Function() isIdle}) => _add(() async {
    if (_kept?.readLeft() case final OpenChannel left when _kept!.isGoingBack) {
      return _findLeft(left) == null ? _leaveToServer(left) : null;
    }
    if (_kept?.readLeft() == null) {
      return;
    }

    final session = await _findSession();
    // Whoever comes second finds nothing any more.
    final left = _kept!.readLeft();
    if (left == null) {
      return;
    }

    if (_isStillOpen(left, session)) {
      return _returnOpen(left);
    }
    // The end of the session has given back what was played as it was sent.
    if (!left.isConverted) {
      return _kept.strike(left);
    }

    _leaveToServer(left);
    bool isFree() => isIdle() && !_isClaiming;
    if (await _isRecording() || !await _isConverting(session, isFree: isFree) || left != _kept.readLeft()) {
      return;
    }

    final hasEnded = _hasJustEnded(left);
    final isInTime = hasEnded.then((_) => true).timeout(endedConversionLimit, onTimeout: () => false);
    _streams.waitFor(isInTime);
    if (await hasEnded && (await isInTime || isIdle())) {
      await _reportReturned(left);
    }
  });

  Future<void> _returnOpen(OpenChannel left) async {
    if (left.isConverted) {
      _leaveToServer(left);
      await _endEncoding(left.playSessionId);
    }
    if (left != _kept!.readLeft()) {
      return;
    }

    // Before the server hears of it, or the next start might give it back once more.
    _kept.strike(left);
    try {
      await _reportReturned(left);
    } on ServerUnreachable catch (error) {
      error.wasHeard ? null : _kept.putBack(left);
      rethrow;
    }
  }

  Future<void> _reportReturned(OpenChannel left) async {
    await _reportEnd(left);
    _streams.settle(left.liveStreamId);
  }

  void _leaveToServer(OpenChannel channel) =>
      _streams.leaveToServer(channel, now: _now(), onOver: () => _kept?.strike(channel));

  OpenChannel? _findLeft(OpenChannel channel) => _streams.findLeft(channel.liveStreamId, now: _now());

  /// What the server knows of this person on this device.
  Future<SessionInfoDto?> _findSession() async {
    final sessions = await _client.session.getSessions(deviceId: _client.identity.deviceId);
    return sessions
        .where((session) => session.client == _client.identity.client && session.userId == _kept!.userId)
        .firstOrNull;
  }

  /// Whether the server has not noticed yet that the app had ended, and took the new start for the old one. Then it has not
  /// given [left] back with the session. Nor with a conversion: either there was none yet, or the server itself keeps it
  /// going for as long as it believes that the channel plays.
  static bool _isStillOpen(OpenChannel left, SessionInfoDto? session) {
    final state = session?.playState;
    final hasNoConversion = !left.isConverted || session?.transcodingInfo == null;
    final isPlaying =
        session?.nowPlayingItem != null && state?.isPaused == false && state?.mediaSourceId == left.sourceId;
    return isPlaying || (hasNoConversion && state?.liveStreamId == left.liveStreamId);
  }

  /// Whether the server shows that it converts something for this device. One that has only just begun takes a few seconds for
  /// that, and would not end before when it is told to. Only while nothing can begin here is it that of the last start.
  Future<bool> _isConverting(SessionInfoDto? session, {required bool Function() isFree}) async {
    var shown = session;
    for (var looks = 0; isFree(); looks++) {
      if (shown?.transcodingInfo?.framerate != null) {
        return true;
      }
      if (looks == runningConversionLooks) {
        return false;
      }

      await Future<void>.delayed(conversionPause);
      shown = await _findSession();
    }
    return false;
  }

  /// Ends the conversion of what is [left]. Returns whether it was still running until now, so that its end has not given
  /// the channel back. The server does not say so, but shows a conversion without its pace when it has ended, and when it has
  /// just begun. So nothing may begin here meanwhile.
  Future<bool> _hasJustEnded(OpenChannel left) async {
    // Nobody can give it back later: the next look would find a conversion that was over.
    _kept!.strike(left);
    await _endEncoding(left.playSessionId);
    for (var looks = 0; looks < endedConversionLooks; looks++) {
      if (await _findSession() case SessionInfoDto(transcodingInfo: TranscodingInfo(framerate: null))) {
        return true;
      }
      await Future<void>.delayed(conversionPause);
    }
    return false;
  }

  /// A recording is the only one that watches without ever telling the server.
  Future<bool> _isRecording() async => (await _client.liveTv.getTimers(isActive: true)).items.isNotEmpty;

  Future<void> start(PlaybackSnapshot snapshot) => _tell(snapshot);

  Future<void> progress(PlaybackSnapshot snapshot) => _tell(snapshot);

  Future<void> _tell(PlaybackSnapshot snapshot) {
    final moves = snapshot.isPaused ? _moves : ++_moves;
    final (stops, since) = (_stops, _now());
    unawaited(_add(() => _catchUp(snapshot.plan)));
    return _enqueue(
      noted: () async {
        if (stops != _stops && _isLate(since)) {
          // The stop behind it says more, or knows that somebody may have gone on elsewhere since.
          return;
        }
        if (snapshot.isPaused && _isHeld) {
          return _keepGoing(snapshot.plan);
        }

        _isOnElsewhere = _isForgotten = false;
        _noted = snapshot;
        _restedAt = snapshot.isPaused ? moves : _restedAt;
        final facts = _mapProgress(snapshot);
        final isFirst = !_isTold;
        _isTold = true;
        try {
          await _keepAlive(
            () => isFirst
                ? _client.session.reportPlaybackStart(body: PlaybackStartInfo(facts.json))
                : _client.session.reportPlaybackProgress(body: facts),
          );
        } on ServerUnreachable {
          snapshot.isPaused ? elsewhere?.raise() : null;
          rethrow;
        }
        final isLeftPlaying = !snapshot.isPaused && !snapshot.plan.isChannel;
        _leftPlaying = isLeftPlaying ? (place: snapshot.position, at: _now()) : null;
        if (isFirst) {
          _starts++;
        } else {
          _noteTold(snapshot.position);
        }
      },
      unnoted: () async {
        await _withdraw();
        await _keepGoing(snapshot.plan);
      },
    );
  }

  /// The server has one place for each title, and would take the one where it waits here for the newest every few seconds,
  /// while the same person watches it on another device. So it hears nothing more of this one until that goes on, or until
  /// nobody is in it elsewhere when this is asked again.
  Future<void> giveWay(String itemId, {required bool isPaused}) => _enqueue(
    noted: () async {
      final isOnElsewhere = await _findElsewhere(itemId, isPaused: isPaused);
      if (_isResting) {
        _isOnElsewhere = isOnElsewhere;
        await (isAside ? _leaveUnsaid(itemId) : null);
      }
    },
    unnoted: () async {},
  );

  /// Someone wants to go on with it no more, so the server hears nothing of its place until it goes on here after all.
  Future<void> forget(String itemId) => _enqueue(
    noted: () async {
      if (_isResting) {
        _isForgotten = true;
        await _leaveUnsaid(itemId);
      }
    },
    unnoted: () async {},
  );

  /// Out of what plays on the server as well. Of something that says no more it would note the last place after a while, also
  /// where it has not heard of the stop.
  Future<void> _leaveUnsaid(String itemId) async {
    if (_isTold || _leftPlaying != null) {
      _isTold = false;
      await _client.session.reportPlaybackStopped(body: PlaybackStopInfo.of(itemId: itemId, failed: true));
      _leftPlaying = null;
    }
  }

  Future<bool> _findElsewhere(String itemId, {required bool isPaused}) async {
    final sessions = await _client.session.getSessions();
    final own = sessions.where((session) => session.deviceId == _client.identity.deviceId).firstOrNull;
    // A device that went without a word still plays for the server, whose clock may be another one than this.
    bool isSilent(SessionInfoDto other) => switch ((own?.lastActivityDate, other.lastPlaybackCheckIn)) {
      (final DateTime now, final DateTime heard) => now.difference(heard) > silentElsewhereLimit,
      _ => false,
    };
    // Where it only waits there too, whoever turned to it last is there.
    bool isNewer(SessionInfoDto other) => switch ((own?.lastPausedDate, other.lastPausedDate)) {
      // The server does not have it here any more. What an outage has cut off may be about to go on all the same.
      _ when isAside || (isPaused && own?.nowPlayingItem?.id != itemId) => true,
      (null, _) => false,
      (_, null) => true,
      (final DateTime here, final DateTime there) => there.isAfter(here),
    };
    return sessions.any(
      (session) =>
          session.userId == own?.userId &&
          session.deviceId != own?.deviceId &&
          session.nowPlayingItem?.id == itemId &&
          (session.playState?.isPaused == true ? isNewer(session) : !isSilent(session)),
    );
  }

  /// A film's conversion ends once it is [closed], because the player would only ask for more of it. After a goodbye the app
  /// may end at any moment. So a channel then goes back with this report alone, which takes the server longer.
  Future<void> stop(PlaybackSnapshot snapshot, {Future<void>? closed, bool isGoodbye = false}) {
    final (wasHeld, moves, since, number) = (_isHeld, _moves, _now(), elsewhere?.number ?? 0);
    _stops++;
    return _enqueue(
      noted: () async {
        _isTold = false;
        _restedAt = moves;
        final PlaybackSnapshot(:plan, :position) = snapshot;
        // What is far from there was never told.
        final isHeld = wasHeld && (isAside || (position - (_told ?? position)).abs() < leastElsewhere);
        // By the time that a device wakes up again, somebody may have gone on elsewhere. Here it still has its place.
        bool isKnownBetter() => snapshot.isOverElsewhere || isHeld || (_isDoubtedSince(number) && _isLate(since));
        final way = _drop(plan, isGoodbye: isGoodbye);
        if (way.isLeftToServer) {
          await _kept?.leave(plan.channel!);
        }
        // While there is something to end, a report that names it is only answered after the files are deleted.
        if (plan.isShared) {
          await _endBefore(plan, way);
        }
        try {
          PlaybackStopInfo map() => _mapStop(snapshot, way, isKnownBetter: isKnownBetter());
          try {
            final stop = plan.isChannel ? await _reportStopped(map()) : await _reportPlace(map);
            _leftPlaying = null;
            if (!(stop.failed ?? false)) {
              _noteTold(position);
            }
          } finally {
            // That report does not name it then, so this is its only way back, whether or not the server heard of the stop.
            if (plan.channel case final OpenChannel channel when way == _WayBack.number) {
              await _closeUnclaimed(channel);
            } else if (plan.channel case final OpenChannel channel when _isSeated && way.isByReport) {
              await _reportEnd(channel, playSessionId: plan.playSessionId);
            }
          }
          _strike(plan, way);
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
          await _giveBack(snapshot.plan, isGoodbye: isGoodbye);
        }
      },
    );
  }

  bool _isLate(DateTime since) => _now().difference(since) > stopRetryLimit;

  bool _isDoubtedSince(int number) => switch (elsewhere) {
    final OpenQuestion question => question.isOpen && question.number > number,
    null => false,
  };

  Future<PlaybackStopInfo> _reportStopped(PlaybackStopInfo stop) async {
    await _client.session.reportPlaybackStopped(body: stop);
    return stop;
  }

  /// Without this the server keeps the place of the last progress report, also of what was watched to the end. To say it
  /// twice changes nothing, which is not so for a channel. Much later somebody may have gone on with it elsewhere. Returns
  /// what the server took of what [map] says of it by then.
  Future<PlaybackStopInfo> _reportPlace(PlaybackStopInfo Function() map) async {
    final since = _now();
    for (final delay in stopRetryDelays) {
      try {
        return await _reportStopped(map());
      } on ApiException catch (error) {
        final isRefused = error is RequestRejected && !error.isServerError;
        if (isRefused || _isLate(since)) {
          rethrow;
        }

        _logger.debug('The server did not hear where it stopped: $error');
        await Future<void>.delayed(delay);
      }
    }
    return _reportStopped(map());
  }

  /// For when nobody is to know any more what is on, and nothing is open that is reported anyway.
  Future<void> withdraw() => _enqueue(noted: () async {}, unnoted: _withdraw);

  /// The title is over. What was noted of it until now stays, unless someone went on to [place] while nothing was open.
  Future<void> end({Duration? place, bool isAtEnd = false}) => _enqueue(
    noted: () async {
      final noted = _noted;
      _noted = _told = null;
      _furthest = Duration.zero;
      _isOnElsewhere = _isForgotten = false;
      _restedAt = _moves;
      if (noted == null || place == null) {
        await (noted != null && _leftPlaying != null ? _leaveUnsaid(noted.itemId) : null);
        return;
      }

      _leftPlaying = null;
      final PlaybackSnapshot(:itemId, :entryId, :plan) = noted;
      final stop = PlaybackStopInfo.of(
        itemId: itemId,
        playlistItemId: entryId,
        mediaSourceId: plan.source.id,
        positionTicks: place.inTicks,
      );
      await _reportPlace(() => stop);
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
  Future<void> abandon(PlaybackPlan plan, {Future<void>? closed, bool isGoodbye = false}) => _add(() async {
    await closed;
    await _giveBack(plan, isGoodbye: isGoodbye);
  });

  /// For a video that was given back before the server had begun to convert it, or before the player was closed. The
  /// channel is not given back again, because the server counts that, and would take it away from someone else.
  Future<void> endLate(PlaybackPlan plan) => _add(() async {
    // Unless the server never heard that the channel is free, and has it back only when it ends the conversion by itself.
    if (plan.channel case final OpenChannel channel when _findLeft(channel) == channel) {
      return;
    }

    await _endConversion(plan);
  });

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
    _noted = _told = null;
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
    if (_claimed != null) {
      _seats?.keep();
    }
  }

  bool _isSilentAt(DateTime moment) =>
      _wasSilent || (_heardAt != null && moment.difference(_heardAt!) >= heardConversionLimit);

  /// Names no title, because the server writes down whose end it hears of. The report of a stop only gives back a
  /// channel that the server knows to be open here, and is the only way to give that back: closed without it, the server
  /// would take it back a second time, from someone else.
  Future<void> _giveBack(PlaybackPlan plan, {required bool isGoodbye}) async {
    final way = _drop(plan, isGoodbye: isGoodbye);
    final PlaybackPlan(:channel, :isShared, :playSessionId) = plan;
    if (channel == null) {
      return _endConversion(plan);
    }

    if (way.isLeftToServer) {
      await _kept?.leave(channel);
    }
    switch (way) {
      case _WayBack.report:
        await (isShared ? _endBefore(plan, way) : null);
        // Otherwise the report ends the conversion as well.
        await _reportEnd(channel, playSessionId: isShared ? null : playSessionId);
      case _WayBack.goodbye:
        await _reportEnd(channel, playSessionId: playSessionId);
      case _WayBack.number:
        await _endConversion(plan);
        await _closeUnclaimed(channel);
      case _WayBack.conversion:
        break;
    }
    _strike(plan, way);
  }

  /// Ends the conversion of a channel before that goes back, because it hangs once nothing comes any more. Nobody gives the
  /// channel back when the app ends in between, unless its session has it.
  Future<void> _endBefore(PlaybackPlan plan, _WayBack way) async {
    if (way.isLeftToServer) {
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

  /// The server has said that it has the channel back. Of the end of a conversion it says nothing.
  void _strike(PlaybackPlan plan, _WayBack way) {
    final channel = plan.channel;
    if (channel == null || way == _WayBack.conversion || way == _WayBack.number) {
      return;
    }

    way == _WayBack.goodbye ? _streams.settle(channel.liveStreamId) : _seats?.free();
    _kept?.strike(channel);
  }

  _WayBack _drop(PlaybackPlan plan, {required bool isGoodbye}) {
    if (plan != _claimed) {
      return _WayBack.number;
    }

    _claimed = null;
    final channel = plan.channel!;
    final isSilent = _isSilentAt(_now());
    // As long as the session has the channel as well, the app may only hang up after that was taken out.
    if (!channel.isConverted || !isSilent && (!isGoodbye || _isInSession)) {
      return _WayBack.report;
    }

    _leaveToServer(channel);
    _seats?.leave();
    return isSilent ? _WayBack.conversion : _WayBack.goodbye;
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
  Future<void> _reportEnd(OpenChannel channel, {String? playSessionId}) => _viewer.session.reportPlaybackStopped(
    body: PlaybackStopInfo.of(liveStreamId: channel.liveStreamId, playSessionId: playSessionId, failed: true),
  );

  /// A report of its end would do nothing while someone else has it, because the server does not know that it is here.
  Future<void> _closeUnclaimed(OpenChannel channel) async {
    await _client.mediaInfo.closeLiveStream(liveStreamId: channel.liveStreamId);
    _kept?.strike(channel);
  }

  PlaybackStopInfo _mapStop(PlaybackSnapshot snapshot, _WayBack way, {required bool isKnownBetter}) {
    final isGivenBack = way.isByReport && !_isSeated;
    return PlaybackStopInfo.of(
      itemId: snapshot.itemId,
      playlistItemId: snapshot.entryId,
      mediaSourceId: snapshot.plan.source.id,
      liveStreamId: isGivenBack ? snapshot.plan.source.liveStreamId : null,
      // The conversion of a film ends afterwards.
      playSessionId: snapshot.plan.isChannel && (isGivenBack || way == _WayBack.number)
          ? snapshot.plan.playSessionId
          : null,
      positionTicks: isKnownBetter ? null : snapshot.position.inTicks,
      // Of one that failed the server notes nothing.
      failed: isKnownBetter ? true : null,
    );
  }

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
