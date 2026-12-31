import 'dart:async';
import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/account.dart';
import '../accounts/profile.dart';
import '../library/item_abilities.dart';
import '../library/item_facts.dart';
import '../library/item_query.dart';
import '../library/item_source.dart';
import '../limits/children.dart' show ChangedMeanwhile;
import '../plugin/plugin_answer.dart';
import '../plugin/server_plugin.dart';
import '../ports.dart';
import '../realtime/server_events.dart';
import 'simple_page.dart';

/// A kind crosses library boundaries. Jellyfin orders and pages the whole set for this person.
enum SimpleLibrary {
  films([BaseItemKind.movie]),
  series([BaseItemKind.series]),
  channels([]),
  music([BaseItemKind.musicAlbum]),
  photos([BaseItemKind.photoAlbum, BaseItemKind.photo]),
  videos([BaseItemKind.video]),
  books([BaseItemKind.book, BaseItemKind.audioBook]),
  songs([BaseItemKind.audio]),
  musicVideos([BaseItemKind.musicVideo]),
  playlists([BaseItemKind.playlist]),
  collections([BaseItemKind.boxSet]),
  folders([BaseItemKind.folder]),
  trailers([BaseItemKind.trailer]);

  const SimpleLibrary(this.kinds);

  final List<BaseItemKind> kinds;
  ItemQuery get query => ItemQuery(kinds: kinds);

  static List<SimpleLibrary> alsoIn(Iterable<BaseItemDto> views) {
    final available = {
      for (final view in views)
        ...switch (view.collectionType) {
          CollectionType.movies => [films],
          CollectionType.tvshows => [series],
          CollectionType.livetv => [channels],
          CollectionType.music => [music, songs],
          CollectionType.homevideos => [photos, videos, folders],
          CollectionType.photos => [photos, folders],
          CollectionType.books => [books],
          CollectionType.musicvideos => [musicVideos],
          CollectionType.playlists => [playlists],
          CollectionType.boxsets => [collections],
          CollectionType.trailers => [trailers],
          CollectionType.folders => [folders],
          CollectionType.unknown || null => [films, series, folders, photos, videos, books, songs, musicVideos],
          _ => <SimpleLibrary>[],
        },
    };
    return values.where(available.contains).toList();
  }
}

/// Whether it has a page with the large buttons. Anything else opens as it does without them.
bool hasSimpleTitle(BaseItemDto item) =>
    !item.isMissing &&
    (item.isVideo ||
        switch (item.type) {
          BaseItemKind.series ||
          BaseItemKind.musicAlbum ||
          BaseItemKind.playlist ||
          BaseItemKind.photoAlbum ||
          BaseItemKind.book => true,
          _ => false,
        });

enum SimplePlay { sent, away, notVisible }

/// The person cannot see this title. There is no distinction between missing and restricted.
class TitleNotVisible implements Exception {
  const TitleNotVisible();
}

class SimpleHome {
  SimpleHome({
    required JellyfinClient client,
    required ServerPlugin plugin,
    required Account account,
    required Profile profile,
    required KeyValueStore store,
    required bool Function() isKnown,
    required DateTime Function() now,
  }) : _client = client,
       _plugin = plugin,
       _user = account.userId,
       _profile = profile,
       _key = '${account.id}/simple',
       _store = store,
       _isKnown = (() => !account.isSignedOut && isKnown()),
       _now = now;

  static const _api = '/everyfin/api/simple/1';
  final JellyfinClient _client;
  final ServerPlugin _plugin;
  final String _user;
  final Profile _profile;
  final String _key;
  final KeyValueStore _store;
  final bool Function() _isKnown;
  final DateTime Function() _now;
  int _asked = 0;
  int _received = 0;
  SimplePage? _latest;

  /// Opening a place changes what we show even at the same revision.
  bool isCurrent(SimplePage page) => identical(_latest, page);

  FeatureOffer? get _offer => _plugin.offer(PluginFeature.simple).value;
  bool get available => _offer != null;
  bool get isOn => _offer?.values['enabled'] == true;

  /// Six bare places at once. Only [confirmed] receives titles, after Jellyfin has checked them.
  SimplePage? recall({void Function(SimplePage)? confirmed}) {
    if (!available || !_isKnown()) return null;
    try {
      final kept = jsonDecode(_store.read(_key) ?? 'null');
      if (kept case {
        'account': final String account,
        'limit': final String limit,
        'page': final Map<String, Object?> page,
        'titles': final List<Object?> titles,
      }) {
        if (account != _key || limit != _profile.policy?.limit) return null;
        final bare = _page(_user, page, const [], false, pending: true);
        if (confirmed != null && titles.isNotEmpty) {
          final items = titles.whereType<Map<String, Object?>>().map(BaseItemDto.new).toList();
          unawaited(_confirm(page, items, limit, confirmed));
        }
        return bare;
      }
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
    return null;
  }

  Future<void> _confirm(
    Map<String, Object?> page,
    List<BaseItemDto> items,
    String limit,
    void Function(SimplePage) confirmed,
  ) async {
    final received = _received;
    final ids = {for (final item in items) ?item.id};
    if (ids.isEmpty) return;
    final SimplePage checked;
    try {
      final answer = await _client.library.getItems(
        ids: ids.toList(),
        enableImages: false,
        enableUserData: false,
        enableTotalRecordCount: false,
      );
      final seen = {
        for (final item in answer.items)
          if (!item.isMissing) item.id,
      };
      checked = _page(_user, page, items.where((item) => seen.contains(item.id)), false);
    } on Exception {
      return;
    } on TypeError {
      return;
    }
    if (_isKnown() && available && _profile.policy?.limit == limit && _received == received) confirmed(checked);
  }

  /// What pressing a place with this title would do, without changing the page.
  Future<SimplePlace> resolve(String title) async {
    final answer = await _send('GET', 'start', '/${Uri.encodeComponent(title)}', null);
    if (answer case {'state': 'not_visible'}) throw const TitleNotVisible();
    if (answer case {'title': final String id, 'start': final String start, 'version': final version}) {
      final items = await _titles({id, start}, true);
      final found = {
        for (final item in items)
          if (!item.isMissing) item.id: item,
      };
      if (!_isKnown() || !available || found[id] == null || found[start] == null) throw const TitleNotVisible();
      return SimplePlace(number: 0, now: _now, title: found[id], start: _version(found[start]!, version));
    }
    throw const FormatException('Missing start');
  }

  Future<List<SimpleLibrary>> otherLibraries() async =>
      SimpleLibrary.alsoIn((await _client.userView.getUserViews()).items);

  Uri picture(SimplePlace place) => _client.resolve('$_api/$_user/picture/${place.number}/${place.stamp}');

  Future<SimplePage> read([String? owner]) => _ask(owner ?? _user);

  Future<SimplePage> setOn(SimplePage page, bool on) => _edit(page, {'on': on});

  /// Gives the person the page or takes it away again. Throws [ChangedMeanwhile] when somebody else was faster.
  Future<void> turn({required bool isOn}) async {
    final page = await read();
    final isLate = page.on == isOn;
    if (!isLate && (!available || !_isKnown())) return;
    final next = isLate ? page : await setOn(page, isOn);
    await _plugin.ask();
    if (isLate || next.conflict) throw const ChangedMeanwhile();
  }

  Future<SimplePage> setSubtitles(SimplePage page, SimpleSubtitles subtitles) =>
      _edit(page, {'subtitles': subtitles.name});

  Future<SimplePage> put(SimplePage page, int number, String title, {String? words}) =>
      _edit(page, {'number': number, 'title': title, 'words': ?words});

  Future<SimplePage> carryOn(SimplePage page, int number, {String? words}) => put(page, number, 'carry', words: words);

  Future<SimplePage> clear(SimplePage page, int number) => put(page, number, 'empty');

  Future<SimplePage> _edit(SimplePage page, Map<String, Object?> change) =>
      _ask(page.owner, method: 'PUT', body: {'rev': page.rev, ...change});

  Future<SimplePage> opened(SimplePage page, int number) async {
    final place = page.place(number);
    if (page.owner != _user || !place.isNew) return page;
    return _ask(_user, method: 'POST', suffix: '/opened', body: {'number': number, 'stamp': place.stamp});
  }

  Future<SimplePlay> play(String owner, String title) async =>
      switch (await _send('POST', owner, '/play', {'title': title})) {
        {'state': 'sent'} => SimplePlay.sent,
        {'state': 'away'} => SimplePlay.away,
        {'state': 'not_visible'} => SimplePlay.notVisible,
        _ => throw const FormatException('Unknown answer to Play'),
      };

  Future<Object?> _send(String method, String owner, String suffix, Object? body) async {
    if (!available || !_isKnown()) throw StateError('Simple home page unavailable');
    try {
      return await _client.send(method, '$_api/${Uri.encodeComponent(owner)}$suffix', body: body);
    } on RequestRejected catch (error) {
      if (error.statusCode == 404) unawaited(_plugin.ask());
      rethrow;
    }
  }

  Future<SimplePage> _ask(String owner, {String method = 'GET', String suffix = '', Object? body}) async {
    final own = owner == _user;
    final attempt = own ? ++_asked : null;
    if (own) _latest = null;
    final limit = _profile.policy?.limit;
    Object? answer;
    var conflict = false;
    try {
      answer = await _send(method, owner, suffix, body);
    } on RequestRejected catch (error) {
      if (error.statusCode != 409) rethrow;
      conflict = true;
      answer = error.said;
    }
    if (answer case {'state': 'not_visible'}) throw const TitleNotVisible();
    if (answer is! Map<String, Object?> || answer['places'] is! List<Object?>) {
      throw const FormatException('Missing places');
    }
    final ids = <String>{};
    for (final place in answer['places']! as List<Object?>) {
      if (place case {'title': final String id}) {
        if (id != 'carry') ids.add(id);
        if (place case {'start': final String start} when own) ids.add(start);
        if (place case {'programme': final String programme} when own) ids.add(programme);
      }
    }
    final titles = await _titles(ids, own);
    final page = _page(owner, answer, titles, conflict);
    if (attempt == _asked && _isKnown() && available && limit == _profile.policy?.limit) {
      _received++;
      _latest = page;
      if (limit == null) return page;
      unawaited(
        _store.write(
          _key,
          jsonEncode({
            'account': _key,
            'limit': limit,
            'page': answer,
            'titles': [
              for (final item in titles)
                if (ids.contains(item.id) && !item.isProgramme) {...item.json}..remove('CurrentProgram'),
            ],
          }),
        ),
      );
    }
    return page;
  }

  Future<List<BaseItemDto>> _titles(Set<String> ids, bool own) async => ids.isEmpty
      ? <BaseItemDto>[]
      : (await _client.library.getItems(
          ids: ids.toList(),
          fields: const [...cardFields, ItemFields.childCount],
          enableImageTypes: cardImages,
          imageTypeLimit: 1,
          enableUserData: own,
          enableTotalRecordCount: false,
        )).items;

  BaseItemDto _version(BaseItemDto item, Object? version) {
    if (version case {'id': final String id, 'positionTicks': final int ticks, 'played': final bool played}) {
      return BaseItemDto({
        ...item.json,
        'Id': id,
        'RunTimeTicks': version['runTimeTicks'] ?? item.runTimeTicks,
        'UserData': {'Played': played, 'PlaybackPositionTicks': ticks},
      });
    }
    return item;
  }

  SimplePage _page(
    String owner,
    Map<String, Object?> page,
    Iterable<BaseItemDto> titles,
    bool conflict, {
    bool pending = false,
  }) {
    if (page case {
      'on': final bool on,
      'rev': final int rev,
      'subtitles': final String setting,
      'places': final List<Object?> places,
    }) {
      final subtitles = SimpleSubtitles.values.where((one) => one.name == setting).firstOrNull;
      if (places.length == 6 && subtitles != null) {
        final found = {
          for (final item in titles)
            if (!item.isMissing && item.id != null) item.id!: item,
        };
        return SimplePage(
          owner: owner,
          on: on,
          rev: rev,
          subtitles: subtitles,
          conflict: conflict,
          isConfirmed: !pending,
          places: [
            for (final (i, place) in places.indexed)
              if (pending && place != null)
                SimplePlace(number: i + 1, now: _now, isPending: true)
              else
                _place(i + 1, place, found, owner == _user),
          ],
        );
      }
    }
    throw const FormatException('Unknown simple home page');
  }

  SimplePlace _place(int number, Object? value, Map<String, BaseItemDto> found, bool own) {
    final empty = SimplePlace(number: number, now: _now);
    if (value == null) return empty;
    if (value
        case final Map<String, Object?> place &&
            {'title': final String id, 'stamp': final int stamp, 'at': final String at, 'words': final String? words}) {
      final carry = id == 'carry';
      final main = own ? found[place['start']] : null;
      final start = main == null ? null : _version(main, place['version']);
      final title = carry ? main : found[id];
      final opened = own && place['opened'] == true;
      if (carry && own && place['start'] == null) return SimplePlace(number: number, now: _now, isCarryOn: true);
      if (own && start == null || !carry && title == null || carry && start?.isPlayed == true) return empty;
      return SimplePlace(
        number: number,
        now: _now,
        title: title,
        start: start,
        isCarryOn: carry,
        stamp: stamp,
        at: DateTime.parse(at),
        from: own ? place['from'] as String? : null,
        words: opened ? null : words,
        opened: opened,
        showing: own ? found[place['programme']] : null,
      );
    }
    throw const FormatException('Unknown place');
  }

  /// Listen once per signed-in app. The page decides when it is safe to show a change.
  void Function() listen(
    ServerEvents events, {
    required bool Function() inFront,
    required void Function() changed,
    required void Function(Future<String?> title) requested,
  }) {
    var stopped = false;
    var last = 0;

    Future<String?> claim(String request) async {
      final turn = ++last;
      try {
        final reply = await _client.send('POST', '$_api/ready/$request');
        if (reply case {'state': 'ready', 'title': final String title}) {
          if (!stopped && turn == last && available && _isKnown() && inFront()) return title;
        }
      } on Exception {
        // Another screen may already have answered, or the question has expired.
      }
      return null;
    }

    final messages = events.on(SessionMessageType.generalCommand).where(isSimpleMessage).listen((event) {
      if (!available || !_isKnown()) return;
      switch (event.fields['Arguments']) {
        case {'Everyfin': 'simple-ready', 'Request': final String request}:
          if (inFront() && RegExp(r'^[0-9a-f]{32}$').hasMatch(request)) {
            // Register the choice now. A reply can arrive after another press or a change of viewer.
            requested(claim(request));
          }
        case {'Everyfin': 'simple-switch'}:
          unawaited(_plugin.ask());
          changed();
        case {'Everyfin': 'simple'}:
          changed();
      }
    });
    final stop = events.gaps.listen((_) {
      if (available && _isKnown()) changed();
    });
    return () {
      stopped = true;
      stop();
      unawaited(messages.cancel());
    };
  }
}

bool isSimpleMessage(ServerEvent event) => switch (event.fields) {
  {'Name': 'DisplayMessage', 'Arguments': {'Everyfin': 'simple' || 'simple-switch' || 'simple-ready'}} => true,
  _ => false,
};
