import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'av_capabilities.dart';
import 'av_play.dart';

part 'av_session.dart';

typedef _Offer = ({MediaSourceInfo source, String item, bool retry});

/// Pair this with the same [AvPlayer] in Playback. Core normally tries a remux before converting.
/// A clock that never starts gets just one more try, with both streams made anew.
class AvPlanner extends PlaybackPlanner {
  AvPlanner({
    required this.player,
    required JellyfinClient client,
    required super.findCapabilities,
    super.device,
    super.findPolicy,
    super.now,
  }) : _simple = PlaybackPlanner(client: client, findCapabilities: () => AvCapabilities.conversion),
       super(client: client);

  final AvPlayer player;
  final PlaybackPlanner _simple;

  @override
  bool isDrawnIn(MediaStream subtitle) => isPgs(subtitle) || super.isDrawnIn(subtitle);

  @override
  Future<PlaybackPlan> plan(PlaybackRequest request) async {
    final stalled = player._stalled;
    player._stalled = null;
    final retry =
        stalled != null &&
        request.delivery != Delivery.original &&
        request.itemId == stalled.item &&
        request.source.id == stalled.source.id;
    if (retry && (stalled.retry || !canConvertPicture)) {
      throw const NoPlayableStream(null);
    }
    final pictures = request.source.subtitleStreams.any((s) => s.index == request.subtitleIndex && isPgs(s));
    if (retry || pictures) {
      request = PlaybackRequest(
        itemId: request.itemId,
        kind: request.kind,
        source: request.source,
        audioIndex: request.audioIndex,
        subtitleIndex: request.subtitleIndex,
        areSubtitlesDrawnIn: pictures || request.areSubtitlesDrawnIn,
        maxBitrate: request.maxBitrate,
        delivery: retry ? Delivery.converted : request.delivery,
        custom: retry ? const CustomQuality(codec: 'h264', lines: 1080) : request.custom,
        isSoundConverted: retry || request.isSoundConverted,
        isSoundAlone: request.isSoundAlone,
        isFromServer: request.isFromServer,
      );
    }
    final plan = retry ? await _simple.plan(request) : await super.plan(request);
    // Preloading a different title can finish between the server's answer and open.
    player._offers[plan.uri] = (source: plan.source, item: request.itemId, retry: retry);
    return plan;
  }
}

/// One per TV. A seek can keep the decoder busy even after the page has gone.
class AvPlayer implements VideoPlayer {
  AvPlayer(this._av);

  final AvPlay? _av;
  void Function()? onFirstMovement;
  String? _frozen;
  bool frozeAtStart(String item) => item == _frozen;
  AvSession? _current;
  AvSession? _closing;
  AvRect _frame = fullScreen;
  PictureShape _shape = PictureShape.fit;
  bool _hidden = false;
  final _offers = Expando<_Offer>();
  _Offer? _stalled;

  @override
  Future<AvSession> open(
    Uri uri, {
    bool isGrowing = false,
    ExpectedPicture? picture,
    bool hasSound = false,
    bool isSoundAlone = false,
  }) async {
    _current?._finish(AvSession._closed);
    _frozen = null;
    final av = _av;
    if (av == null) throw const PlayerMissing('AVPlay');
    final canOpen = switch (uri.scheme) {
      'file' => uri.hasAbsolutePath,
      'http' || 'https' => uri.host.isNotEmpty,
      _ => false,
    };
    if (!uri.isAbsolute || !canOpen) {
      throw const PlayerException('Invalid media address');
    }
    final session = _current = AvSession._(
      this,
      av,
      uri,
      _offers[uri],
      growing: isGrowing,
      picture: isSoundAlone ? null : picture,
      hasSound: hasSound,
    );
    if (_hidden) {
      session._hide();
    } else {
      await session._open();
    }
    return session;
  }

  void setFrame(AvRect frame) {
    _frame = frame;
    _current?._place();
  }

  @override
  void setPictureShape(PictureShape shape) {
    _shape = shape;
    _current?._place();
  }

  /// On return the picture is restored paused. Only a new press can start it again.
  void setHidden(bool hidden) {
    if (hidden == _hidden) return;
    _hidden = hidden;
    hidden ? _current?._hide() : _current?._show();
  }

  @override
  void expect(NextSong? next) {}

  @override
  void rest() {
    _current?._finish(AvSession._closed);
    _stalled = null;
  }
}
