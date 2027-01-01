import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../library/item_query.dart';
import '../plugin/plugin_answer.dart';
import '../plugin/server_plugin.dart';
import 'simple_home.dart';
import 'simple_page.dart';

class CarePerson {
  const CarePerson(this.id, this.name, {this.helpers = const {}, this.rev = '', this.disabled = false});

  factory CarePerson.read(Map<String, Object?> json) => CarePerson(
    json['id']! as String,
    json['name']! as String,
    rev: json['rev'] as String? ?? '',
    helpers: (json['helpers'] as List<Object?>? ?? []).whereType<String>().toSet(),
    disabled: json['disabled'] == true,
  );

  final String id;
  final String name;
  final Set<String> helpers;
  final String rev;
  final bool disabled;
}

/// Looking after the home pages of others. Only a visit to one or a choice in More needs the list of people.
class Care {
  Care({required JellyfinClient client, required ServerPlugin plugin, required this.home, required this.me})
    : _client = client,
      _plugin = plugin;

  static const _api = '/everyfin/api/care/1';
  static const _kinds = [
    BaseItemKind.movie,
    BaseItemKind.series,
    BaseItemKind.video,
    BaseItemKind.musicVideo,
    BaseItemKind.musicAlbum,
    BaseItemKind.playlist,
    BaseItemKind.tvChannel,
    BaseItemKind.photoAlbum,
    BaseItemKind.folder,
    BaseItemKind.book,
  ];

  final JellyfinClient _client;
  final ServerPlugin _plugin;
  final SimpleHome home;
  final String me;
  final Map<String, CarePerson> people = {};

  Map<String, Object?>? get _offer => _plugin.offer(PluginFeature.care).value?.values;
  bool get isAdministrator => _offer?['administrator'] == true;
  bool get hasHelpers => _offer?['hasHelpers'] == true;
  bool get looksAfter => home.available && _offer?['looksAfter'] == true;

  /// On the page of somebody, or on one of their own.
  bool canPut(BaseItemDto item) => item.id != null && _kinds.contains(item.type) && (looksAfter || home.isOn);

  Future<List<String>> helpers() async {
    final answer = await _client.send('GET', '$_api/me');
    if (answer case {'helpers': final List<Object?> names}) return names.whereType<String>().toList();
    return const [];
  }

  Future<void> load() async {
    final answer = await _client.send('GET', isAdministrator ? '$_api/people' : '$_api/me');
    if (answer case {'people': final List<Object?> list}) {
      people.clear();
      for (final entry in list.whereType<Map<String, Object?>>()) {
        final person = CarePerson.read(entry);
        people[person.id] = person;
      }
    } else {
      throw const FormatException('Missing people');
    }
  }

  /// Whose page there is to choose. [mine] is there for a title, when they have such a page.
  Future<List<CarePerson>> findPeople({CarePerson? mine}) async {
    if (looksAfter) {
      await load();
    } else {
      people.clear();
    }
    return [
      if (home.isOn) ?mine,
      for (final person in people.values)
        if (!person.disabled && person.id != me) person,
    ];
  }

  /// A small check of this particular choice, even if the helper still looks after other people.
  Future<bool> stillHelps(String id) async {
    if (!looksAfter) return false;
    try {
      await _client.send('GET', '$_api/people/$id');
    } on RequestRejected catch (error) {
      if (error.statusCode == 404 || error.statusCode == 403) {
        unawaited(_plugin.ask());
        return false;
      }
    } on ApiException {
      // A server out of reach says nothing about a change of helpers.
    }
    return true;
  }

  Future<bool> changeHelpers(CarePerson person, Set<String> helpers) async {
    try {
      final saved = await _client.send(
        'PUT',
        '$_api/people/${person.id}',
        body: {'rev': person.rev, 'helpers': helpers.toList()},
      );
      people[person.id] = CarePerson.read(saved! as Map<String, Object?>);
      return true;
    } on RequestRejected catch (error) {
      if (error.statusCode != 409) rethrow;
      await load();
      return false;
    }
  }

  /// Where a helper looks for a title: in their own libraries. Channels are there too when the server has no library for
  /// them.
  Future<List<BaseItemDto>> findLibraries({required bool canWatchChannels}) async {
    final views = (await _client.userView.getUserViews()).items;
    return [
      if (canWatchChannels && !views.any((view) => view.collectionType == CollectionType.livetv))
        BaseItemDto.of(collectionType: CollectionType.livetv),
      for (final view in views)
        if (view.collectionType != CollectionType.boxsets) view,
    ];
  }

  /// What there is to put on a page in one [library], or everywhere by a [term]. Channels have a list of their own.
  static ItemQuery titlesIn(BaseItemDto? library, {String? term}) => ItemQuery(
    parentId: library?.id,
    term: term,
    kinds: switch (library?.collectionType) {
      CollectionType.movies => const [BaseItemKind.movie],
      CollectionType.tvshows => const [BaseItemKind.series],
      CollectionType.music => const [BaseItemKind.musicAlbum, BaseItemKind.playlist],
      CollectionType.books => const [BaseItemKind.book],
      CollectionType.playlists => const [BaseItemKind.playlist],
      CollectionType.homevideos ||
      CollectionType.photos => const [BaseItemKind.photoAlbum, BaseItemKind.folder, BaseItemKind.video],
      _ => _kinds,
    },
  );
}

enum CareAnswer { saved, changed, hidden, lost, sent, away }

/// One home page while a helper has it open. One change goes after the other, and each says what became of it.
class CareVisit {
  CareVisit(this.care, CarePerson person, SimplePage page) : _person = person, _page = page;

  /// The server refuses more.
  static const mostLetters = 200;

  final Care care;
  final CarePerson _person;
  SimplePage get page => _page;
  SimplePage _page;
  bool _isBusy = false;

  /// The change that somebody else has got in before.
  Future<SimplePage> Function()? retry;

  CarePerson get person => care.people[page.owner] ?? _person;
  bool get isMine => page.owner == care.me;
  Iterable<CarePerson> get helpers => care.people.values.where((one) => person.helpers.contains(one.id));
  Iterable<CarePerson> get candidates =>
      care.people.values.where((one) => one.id != page.owner && (!one.disabled || person.helpers.contains(one.id)));

  /// Whether this page is still theirs to change, as far as the plugin has said.
  bool get isOffered => care.home.available && (isMine || care.looksAfter);

  /// Null while an earlier change is on its way. What went wrong otherwise is thrown.
  Future<CareAnswer?> change(Future<SimplePage> Function() save) => _ask(() async {
    show(await save());
    if (page.conflict) retry = save;
    return page.conflict ? CareAnswer.changed : CareAnswer.saved;
  });

  void show(SimplePage next) {
    _page = next;
    retry = null;
  }

  Future<CareAnswer?> setOn() {
    final on = !page.on;
    return change(() => care.home.setOn(page, on));
  }

  Future<CareAnswer?> put(int number, BaseItemDto title, {String words = ''}) =>
      change(() => care.home.put(page, number, title.id!, words: words.isEmpty ? null : words));

  Future<CareAnswer?> play(BaseItemDto title) => _ask(
    () async => switch (await care.home.play(page.owner, title.id!)) {
      SimplePlay.sent => CareAnswer.sent,
      SimplePlay.away => CareAnswer.away,
      SimplePlay.notVisible => CareAnswer.hidden,
    },
  );

  Future<CareAnswer?> toggleHelper(String id) => _ask(() async {
    final helpers = {...person.helpers};
    if (!helpers.remove(id)) helpers.add(id);
    return await care.changeHelpers(person, helpers) ? CareAnswer.saved : CareAnswer.changed;
  });

  Future<CareAnswer?> _ask(Future<CareAnswer> Function() work) async {
    if (_isBusy) return null;
    if (!isOffered) return CareAnswer.lost;
    _isBusy = true;
    try {
      return await work();
    } on TitleNotVisible {
      return CareAnswer.hidden;
    } on RequestRejected catch (error) {
      if (error.statusCode == 404 || error.statusCode == 403) return CareAnswer.lost;
      rethrow;
    } finally {
      _isBusy = false;
    }
  }

  /// Whether somebody has taken this page from the helper. One who is just changing something hears that by it.
  Future<bool> isOver() async => !isMine && !_isBusy && !await care.stillHelps(page.owner);
}
