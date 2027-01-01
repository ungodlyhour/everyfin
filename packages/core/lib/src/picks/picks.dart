import 'dart:async';
import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/account.dart';
import '../library/item_facts.dart';
import '../library/library.dart';
import '../observable.dart';
import '../playback/playback.dart';
import '../playback/queue_player.dart';
import '../plugin/plugin_answer.dart';
import '../plugin/server_plugin.dart';
import '../ports.dart';
import '../remote/remote_player.dart';
import 'pick.dart';
import 'pick_round.dart';

/// Whether what somebody chose for everybody plays now.
enum PickStart {
  begun,

  /// Somebody has seen it by now, or may not see it any more.
  notForAll,

  /// The server knows nothing of that round any more.
  over,

  /// Meanwhile they have chosen something else, or somebody else has come, or nobody looks at it any more.
  givenUp,
}

/// For whom what plays counts as watched, where they did not begin it by [Picks.play].
enum PickNews {
  /// For everybody in the round, as they have found it there.
  together,

  /// For whoever is signed in, because it is a version that somebody may not see, or that is too long.
  alone,

  /// For whoever is signed in, because the server does not count it for the others: it knows nothing of the round any more,
  /// it suits one of them no more, or it did not answer.
  notCounted,
}

/// Something to watch for people who sit together in front of this device, with the help of our plugin on the server. What
/// they have chosen counts as watched for all of them once it was seen to its end here.
class Picks {
  Picks({
    required this.host,
    required AccountStore accounts,
    required JellyfinClient Function(Account account) clientOf,
    required ServerPlugin plugin,
    required Library library,
    required QueuePlayer player,
    required KeyValueStore store,
    required void Function(Account account) onRefused,
    required void Function(PickNews news) onNews,
    required Logger logger,
  }) : _accounts = accounts,
       _clientOf = clientOf,
       _plugin = plugin,
       _library = library,
       _player = player,
       _store = store,
       _onRefused = onRefused,
       _onNews = onNews,
       _logger = logger {
    _player.state.listen(_onPlayer);
    _player.playback.state.listen(_onPlayback);
  }

  static const _address = '/everyfin/api/picks/1';

  /// Whoever is signed in. What is chosen plays in their name.
  final Account host;
  final AccountStore _accounts;
  final JellyfinClient Function(Account account) _clientOf;
  final ServerPlugin _plugin;
  final Library _library;
  final QueuePlayer _player;
  final KeyValueStore _store;
  final void Function(Account account) _onRefused;

  final void Function(PickNews news) _onNews;
  final Logger _logger;

  late final Observable<FeatureOffer?> offer = _plugin.offer(PluginFeature.picks);

  /// The one that was opened last.
  PickRound? _round;

  /// What plays for several people, and in which round they chose it.
  ({String round, Pick pick})? _show;

  /// What in the queue the server was asked about last, as it did not begin by [play].
  String? _entryId;

  /// Whether something is shown before it, such as a trailer.
  bool _isLedUp = false;
  bool _isAlone = false;

  /// Everybody else on this device whom the same server knows.
  List<Account> get others => _findOthers(host, _accounts);

  static List<Account> _findOthers(Account host, AccountStore accounts) => [
    for (final account in accounts.all.value)
      if (account.serverId == host.serverId && account.id != host.id && !account.isSignedOut) account,
  ];

  /// Whether [host] is offered this as far as anybody knows who has not signed in yet.
  static bool isLikelyFor(Account host, {required AccountStore accounts, required KeyValueStore store}) =>
      !host.isSignedOut &&
      ServerPlugin.recall(store, host.id)?.offer(PluginFeature.picks) != null &&
      _findOthers(host, accounts).isNotEmpty;

  /// Whether there is anybody to choose with, on a server that can help with it.
  bool get isOffered => offer.value != null && others.isNotEmpty;

  /// Whether what is started here plays on another device, where nobody but the [host] is known to watch.
  bool get isElsewhere => _player.director is RemotePlayer;

  /// Begins with those who were there the last time. Whoever has a PIN has to enter it first.
  PickRound open() => _round = PickRound(
    host: host,
    others: [...findLikely().where((account) => account.pin == null)],
    clientOf: _clientOf,
    library: _library,
    hasLimits: _plugin.answer.value?.isOn(PluginFeature.limits) != null,
    onFound: _remember,
    onGone: () => unawaited(_plugin.ask()),
    onRefused: _onRefused,
    logger: _logger,
  );

  static String _keyOf(Account account) => '${account.id}/picks';

  /// Who was there when the [host] last chose something with others. As long as nobody has, it can only be the one other
  /// person that there is.
  List<Account> findLikely() {
    final others = this.others;
    final known = _recall();
    return known == null
        ? (others.length == 1 ? others : const [])
        : [...others.where((account) => known.contains(account.userId))];
  }

  List<Object?>? _recall() {
    try {
      return switch (jsonDecode(_store.read(_keyOf(host)) ?? 'null')) {
        final List<Object?> known => known,
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  /// Each of them may be the one who is signed in the next time. It goes with them when they leave this device.
  void _remember(List<Account> people) {
    for (final account in people) {
      if (_accounts.find(account.id) != null) {
        unawaited(
          _store.write(
            _keyOf(account),
            jsonEncode([
              for (final other in people)
                if (other.id != account.id) other.userId,
            ]),
          ),
        );
      }
    }
  }

  /// Plays [pick] for everybody in the [round], once the server has said that it still suits all of them. Throws when it
  /// says nothing.
  Future<PickStart> play(PickRound round, Pick pick) async {
    final (:start, :begin) = await ask(round, pick);
    unawaited(begin?.call());
    return start;
  }

  /// The same for whoever has to make room for it first. Nothing plays before they begin, which they can only when that is
  /// what came of it.
  Future<({PickStart start, Future<bool> Function()? begin})> ask(PickRound round, Pick pick) async {
    final (asked, choice, id) = (_player.ask(), round.choice, round.id);
    var chosen = pick;
    if (!isElsewhere) {
      final (:start, :versions) = await _tell(id, pick);
      if (asked != _player.asked.value || round.isClosed || choice != round.choice || id != round.id) {
        return (start: PickStart.givenUp, begin: null);
      }

      if (start != PickStart.begun) {
        return (start: start, begin: null);
      }

      chosen = Pick(item: pick.item, start: pick.start, versions: versions, genre: pick.genre);
    }

    final show = isElsewhere ? null : (round: id!, pick: chosen);
    return (
      start: PickStart.begun,
      begin: () {
        _begin(show);
        return _player.play(chosen.start, tracks: TrackChoice(sourceId: chosen.start.id));
      },
    );
  }

  Future<({PickStart start, Set<String> versions})> _tell(String? round, Pick pick) async {
    if (round == null) {
      return (start: PickStart.over, versions: const <String>{});
    }

    final said = await _clientOf(host).send('POST', '$_address/$round/play', body: {'title': pick.item.id});
    return switch (said) {
      {'state': 'ready', 'start': final String start, 'versions': final List<Object?> versions}
          when start == pick.start.id =>
        (start: PickStart.begun, versions: {...versions.whereType<String>()}),
      {'state': 'gone'} => (start: PickStart.over, versions: const <String>{}),
      // Another one would begin than what is on the screen.
      {'state': 'not_for_you' || 'ready'} => (start: PickStart.notForAll, versions: const <String>{}),
      _ => throw FormatException('No answer of the plugin: $said'),
    };
  }

  void _begin(({String round, Pick pick})? show) {
    _show = show;
    _isLedUp = _isAlone = false;
  }

  void _onPlayer(QueuePlayerState state) {
    if (state.phase == QueuePhase.idle) {
      // Whoever begins it again may have others around them.
      _begin(null);
      _entryId = null;
    }
    if (state.phase != QueuePhase.open) {
      return;
    }

    final (id, entryId) = (state.item?.id, _player.queue.state.value.current?.id);
    if (_player.isLeadingUp) {
      _isLedUp = _show != null;
    } else if (_show case (:final round, :final pick) when pick.versions.contains(id)) {
      if (_isLedUp) {
        _isLedUp = false;
        unawaited(_tellAgain(round, pick));
      }
    } else if (entryId != _entryId) {
      _entryId = entryId;
      _begin(null);
      unawaited(_onOther(id, entryId));
    }
  }

  /// Whoever looks closer at something in an open round, and plays it from there, means it for all of them as well. When the
  /// server does not count it for all of them, that is said.
  Future<void> _onOther(String? itemId, String? entryId) async {
    final round = _round;
    final isForOne = isElsewhere || _player.isUnnoted.value;
    if (round == null || round.isClosed || round.people.value.length < 2 || isForOne) {
      return;
    }

    final pick = round.state.value.picks
        .where((pick) => {pick.item.id, pick.start.id, ...pick.versions}.contains(itemId))
        .firstOrNull;
    if (pick == null) {
      return;
    }

    final id = round.id;
    ({PickStart start, Set<String> versions})? said;
    try {
      said = await _tell(id, pick);
    } on Exception catch (error) {
      _logger.debug('The server does not know that it plays for all of them: $error');
    }

    // Something else is on by now.
    if (_player.queue.state.value.current?.id != entryId) {
      return;
    }

    if (said case (start: PickStart.begun, :final versions)) {
      _begin((round: id!, pick: Pick(item: pick.item, start: pick.start, versions: versions, genre: pick.genre)));
      _isAlone = !versions.contains(itemId);
      _onNews(_isAlone ? PickNews.alone : PickNews.together);
      return _onPlayback(_player.playback.state.value);
    }

    // Without an answer it is asked once more when it opens again, such as once the server is back.
    _entryId = said == null ? null : entryId;
    _onNews(PickNews.notCounted);
  }

  /// The server takes whatever plays for longer than a trailer for another film. It hears that this one only begins now.
  Future<void> _tellAgain(String round, Pick pick) async {
    try {
      await _tell(round, pick);
    } on Exception catch (error) {
      _logger.debug('The server may not know that it still plays for all of them: $error');
    }
  }

  void _onPlayback(PlaybackState playing) {
    final show = _show;
    if (show == null || _isAlone || !show.pick.versions.contains(playing.item?.id)) {
      return;
    }

    if (playing.source?.id case final String version when !show.pick.versions.contains(version)) {
      _isAlone = true;
      _onNews(PickNews.alone);
    }
  }

  /// Whether somebody has begun [pick] by now, so that it is nothing new for them any more.
  Future<bool> hasBegun(Pick pick) async {
    final item = await _library.getItem(pick.start.id!);
    return item.isPlayed || item.resumePosition > Duration.zero;
  }
}
