import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/profile.dart';
import '../constants.dart';
import '../ports.dart';
import 'playback.dart';

/// Whether to tell somebody of a plugin with which a server gets subtitles out of its videos before anyone waits for
/// them. That is for those who can install it, when they do wait and the server is known not to have it.
class SubtitleAdvice {
  SubtitleAdvice({
    required JellyfinClient client,
    required Playback playback,
    required Profile profile,
    required Logger logger,
  }) : _client = client,
       _playback = playback,
       _profile = profile,
       _logger = logger;

  /// Subtitle Extract, by Jellyfin, and ours. Either of them does it.
  static const _plugins = {'cd893c24b59e406087b2184070e1bf68', '8bb281054e1b44b2b182183a628b20bf'};

  final JellyfinClient _client;
  final Playback _playback;
  final Profile _profile;
  final Logger _logger;

  /// Since when somebody waited as the server was last asked, and as it last had no such plugin.
  DateTime? _asked;
  DateTime? _missed;

  /// Whether it is ours that they are told of, and not Jellyfin's. Only tests change it.
  bool namesOurs = isPluginPublished;

  bool get isDue => _missed != null && _missed == _playback.subtitleWait.value;

  /// Asks the server once each time that somebody waits.
  void tick() {
    final since = _playback.subtitleWait.value;
    final isWaiting = _playback.subtitlesWaited >= subtitlePatience && !_playback.state.value.isGrowing;
    if (isWaiting && since != _asked && _profile.isAdministrator) {
      _asked = since;
      unawaited(_ask(since));
    }
  }

  Future<void> _ask(DateTime? since) async {
    try {
      if (_isMissingFrom(await _client.send('GET', '/Plugins'))) {
        _missed = since;
      }
    } on Exception catch (error) {
      _logger.debug('Nobody knows which plugins the server has: $error');
    }
  }

  /// One that is turned off is known to whoever did that. An answer that is not a list, or does not say what is on it,
  /// comes from something in between, and nobody knows then.
  static bool _isMissingFrom(Object? plugins) =>
      plugins is List &&
      plugins.every(
        (plugin) => switch (plugin) {
          {'Id': final String id} => !_plugins.contains(id),
          _ => false,
        },
      );
}
