import 'dart:async';

import '../accounts/profile.dart';
import '../constants.dart';
import '../playback/line_mark.dart';
import '../playback/viewing_settings.dart';
import 'remote_player.dart';

/// Moves along what another device plays. That goes there once the hand rests, because each jump takes the device a moment.
class RemoteMark extends LineMark {
  RemoteMark({required RemotePlayer remote, required Profile profile, required super.steady})
    : _remote = remote,
      _profile = profile {
    // The device shows it as well, if it can.
    target.listen(_remote.aim);
  }

  final RemotePlayer _remote;
  final Profile _profile;

  @override
  String? get itemId => _remote.item?.id;

  @override
  bool get canSeek => _remote.playState.canSeek ?? false;

  @override
  Duration get position => _remote.position;

  @override
  bool get isPlaying => _remote.isPlaying;

  @override
  Duration get length => _remote.duration;

  @override
  Duration get last => length - scrubMargin;

  @override
  bool get isComingIn => false;

  @override
  List<Duration> get edges => const [];

  @override
  Duration skipOf(int direction) => direction > 0 ? _profile.skipForwardLength : _profile.skipBackLength;

  @override
  Duration get rest => scrubDelay;

  @override
  Duration landingFor(Duration place) => place;

  @override
  void jumpTo(Duration place) => unawaited(_remote.seekTo(place));

  @override
  void jumpToLive() {}
}
