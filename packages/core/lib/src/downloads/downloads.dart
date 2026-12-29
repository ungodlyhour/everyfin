import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/account.dart';
import '../background.dart';
import '../constants.dart';
import '../observable.dart';
import '../playback/capabilities.dart';
import '../playback/device_profile.dart';
import '../playback/stream_facts.dart';
import '../playback/title_copy.dart';
import '../ports.dart';
import '../preferences.dart';
import 'download_wish.dart';
import 'night_orders.dart';
import 'person_downloads.dart';
import 'title_files.dart';

/// The track of [file] that the player would begin with for someone, which is the one that a copy has inside. Null for what
/// the server decides.
typedef FindSound = int? Function(Account account, BaseItemDto item, MediaSourceInfo file);

/// What is on this device for its people, or on its way: what each of them wants, and the files that takes. Two who want
/// the same title share its file.
///
/// Every wish is a file of its own in the folder, with all that is known of its titles. What is there and what still has
/// to come follows from what the folder holds, so nothing else has to be kept in step with it.
class Downloads {
  Downloads({
    required AccountStore accounts,
    required ClientFactory newClient,
    required DownloadFolder folder,
    required Fetcher fetcher,
    required FileReader files,
    required Background background,
    required KeyValueStore store,
    required PlaybackCapabilities Function() findCapabilities,
    required DevicePreferences device,
    required Logger logger,
    required DateTime Function() now,
    required DeviceClock clock,
    FindSound? findSound,
    bool Function(Account account)? isTimeLimited,
  }) : _accounts = accounts,
       _newClient = newClient,
       _folder = folder,
       _fetcher = fetcher,
       _files = files,
       _background = background,
       _store = store,
       _findCapabilities = findCapabilities,
       _device = device,
       _logger = logger,
       _now = now,
       _clock = clock,
       _findSound = findSound,
       _isTimeLimited = isTimeLimited;

  static const _wishPrefix = 'wish-';

  /// The server ends what it converts for a device when that begins to play something else. So copies are for another one.
  static const _ofCopies = '-copies';

  final AccountStore _accounts;
  final ClientFactory _newClient;
  final DownloadFolder _folder;
  final Fetcher _fetcher;
  final FileReader _files;
  final Background _background;
  final KeyValueStore _store;
  final PlaybackCapabilities Function() _findCapabilities;
  final DevicePreferences _device;
  final Logger _logger;
  final DateTime Function() _now;
  final DeviceClock _clock;
  final FindSound? _findSound;

  /// Whether someone may only watch for so long each day, see [PersonDownloads.isHeld].
  final bool Function(Account account)? _isTimeLimited;

  /// By the ID of their account.
  final _wishes = <String, List<DownloadWish>>{};
  final _people = <String, PersonDownloads>{};

  /// Everything that is in the folder and whole.
  final _present = <String, int>{};

  /// What is on a card that is not in the device, see [DownloadFolder.away].
  final _away = <String>{};
  final _reports = <String, FetchReport>{};

  /// See [isAsked].
  var _asked = const <String>{};

  /// See [mayFileCost].
  var _costly = const <String>{};

  /// All that whoever fetches files was last asked for.
  var _onTheirWay = const <String>{};

  /// What came of each copy, see [TitleCopy.made].
  final _made = <String, StreamFacts>{};

  /// How much there was of each file that comes right now, over the last [fetchPaceSpan].
  final _pace = <String, List<({DateTime at, int received})>>{};

  /// Changes with what is here, or meant to be.
  final revision = Observable(0);

  /// Changes whenever there is more of a file, or something is in its way.
  final progress = Observable(0);

  bool get isFetching => _reports.values.any((report) => report.phase == FetchPhase.running);

  /// Whether somebody here did something that their server has not heard of yet, see [PersonDownloads.note].
  final hasUntold = Observable(false);

  /// Whether somebody looks at the app right now.
  bool Function() isSeen = () => true;

  /// Whether the device has power for what is [unseen], and time. It waits otherwise, with what there is of it. Whoever changes
  /// that calls [settle].
  bool Function() mayLoadUnseen = () => true;

  /// The files that a server has made beforehand while nobody looked at the app, or that come then because it does not make them any
  /// more, whole by now or on their way. The device knows that somebody ordered them for the night, and does without a word about
  /// them until they [see] for themselves. This lasts longer than the app runs, which the device may end and begin several times in
  /// one night.
  Set<String> get unseen => _unseen.names;
  late final _unseen = _KeptNames(_store, 'downloads_unseen');

  /// Those of them that people were told of already, or will be.
  late final _announced = _KeptNames(_store, 'downloads_announced');

  /// The [unseen] files that are here, and that nobody was told of.
  Set<String> get arrivals => {...unseen.where((name) => isHere(name) && !_announced.names.contains(name))};

  /// People are told of these [arrivals], once.
  Future<void> noteAnnounced(Set<String> names) => _announced.write({..._announced.names, ...names});

  /// The servers whose address is watched.
  final _servers = <String>{};

  /// One thing at a time is done in the folder.
  Future<void> _work = Future.value();
  bool _isOpen = false;

  /// Reads what there is, and goes on with what is missing. Nothing is here before that. Throws when the folder cannot
  /// be read. Whatever is to be done in it next tries again then, because nothing may go before it is known what it is.
  Future<void> open() => _add(() async {});

  Future<void> _makeOpen() async {
    if (_isOpen) {
      return;
    }

    final present = await _folder.list();
    final wishes = await _readWishes(present);
    _present.addAll(present);
    _away.addAll(_folder.away);
    _wishes.addAll(wishes);
    _recallMade();
    _isOpen = true;
    _fetcher.reports.listen(_onReport);
    (await _fetcher.recall()).forEach(_note);
    _accounts.all.listen((_) {
      for (final MapEntry(key: id, value: person) in _people.entries.toList()) {
        if (_accounts.find(id)?.isSignedOut ?? true) {
          person.away.revoke();
        }
      }
      settle().ignore();
    });
    _device.downloadsMayCost.listen((_) => settle().ignore());
    await _settle();
  }

  /// Everything of one person. Their notes are kept here as well, see [PersonDownloads.note].
  PersonDownloads of(Account account) => _people[account.id] ??= PersonDownloads(
    account: account,
    downloads: this,
    newClient: () => _clientOf(account.id),
    files: _files,
    findCapabilities: _findCapabilities,
    findChoices: () => ConversionChoices.of(_device),
    findSound: (item, file) => _findSound?.call(account, item, file),
    isTimeLimited: () => _isTimeLimited?.call(account) ?? false,
    store: _store,
    isKnown: () => _accounts.find(account.id) != null,
    isSignedIn: () => !(_accounts.find(account.id)?.isSignedOut ?? true),
    logger: _logger,
    now: _now,
    clock: _clock,
  );

  /// Looks again at what people did without their server. Those whom it has signed out it would not listen to.
  void recountUntold() =>
      hasUntold.value = _accounts.all.value.any((account) => account.token != null && of(account).hasUntold);

  /// How much may still be put here. Throws [PlaceGone].
  Future<int> getRoom() async => await _folder.getRoom() - roomToKeep;

  List<DownloadWish> wishesOf(String accountId) => List.unmodifiable(_wishes[accountId] ?? const []);

  /// Whether [wish] may be fetched where every byte costs something.
  bool mayCost(DownloadWish wish) => wish.mayCost ?? _device.downloadsMayCost.value;

  /// Whether the file is here as a whole.
  bool isHere(String name) => _present.containsKey(name);

  /// The same, or it is on a card that is not in the device.
  bool isOnDevice(String name) => isHere(name) || _away.contains(name);

  /// Whether somebody pressed for this file and has it come, and the app does not only fetch it by itself.
  bool isAsked(String name) => _asked.contains(name);

  /// Whether this file may be fetched where every byte costs something. One wish that allows it is enough.
  bool mayFileCost(String name) => _costly.contains(name);

  FetchReport reportOf(String name) => switch (_present[name]) {
    final int size => FetchReport(name: name, phase: FetchPhase.done, received: size, total: size),
    null when _away.contains(name) => FetchReport(
      name: name,
      phase: FetchPhase.waiting,
      problem: FetchProblem.placeGone,
    ),
    null => _reports[name] ?? FetchReport(name: name, phase: FetchPhase.waiting),
  };

  /// Null when it is not here.
  Uri? locate(String name) => isHere(name) ? _folder.locate(name) : null;

  Future<FilePart> read(String name, {required int start, required int end}) async =>
      FilePart(bytes: await _folder.read(name, start, end), start: start, total: _present[name]!);

  /// Tries again at once, such as when someone asks for it or there is another network. See [Fetcher.retry].
  Future<void> retry({Set<String>? names}) => _fetcher.retry(names: names);

  /// The same for what waits for its server, once that is there. What it refused it would refuse again.
  Future<void> retryAway() => retry(names: _listStopped(FetchProblem.serverAway));

  Set<String> _listStopped(FetchProblem problem) => {
    for (final report in _reports.values)
      if (report.problem == problem) report.name,
  };

  /// Puts [wish] in the place of the same one, or at the end. What is here of that one stays until the same titles are here
  /// as they are wanted now, but files that are [outdated] are fetched again. Throws [NoRoomLeft] when it cannot be kept.
  Future<void> put(String accountId, DownloadWish wish, {Set<String> outdated = const {}}) => _add(() async {
    final account = _accounts.find(accountId);
    if (account == null) {
      return;
    }

    final wishes = _wishes[accountId] ??= [];
    final place = wishes.indexWhere((other) => other.key == wish.key);
    final replacing = place < 0 ? wish : _replace(of(account), wish, before: wishes[place]);
    final kept = replacing.map((title) => _describeMade(account.serverId, title));
    await _writeWish(accountId, kept);
    place < 0 ? wishes.add(kept) : wishes[place] = kept;
    await _deleteHere(outdated);
    await _settle();
  });

  /// Makes something else of a wish as it is by then. Nothing happens to one that was dropped meanwhile, or when [change]
  /// returns the same. Files that are [outdated] with that are fetched again. Whoever has ordered something for the night
  /// sleeps, so what comes otherwise by now is [unseen] like what the server has made.
  Future<void> change(
    String accountId,
    String key,
    DownloadWish Function(DownloadWish wish) change, {
    Set<String> outdated = const {},
  }) => _add(() async {
    final wishes = _wishes[accountId] ?? const [];
    final place = wishes.indexWhere((wish) => wish.key == key);
    final changed = place < 0 ? null : change(wishes[place]);
    if (changed == null || identical(changed, wishes[place])) {
      return;
    }

    await noteUnseen(_listFreed(accountId, wishes[place], changed));
    await _writeWish(accountId, changed);
    wishes[place] = changed;
    await _deleteHere(outdated);
    await _settle();
  });

  /// The names of what no server makes beforehand any more [after] a change, and what is not here.
  Set<String> _listFreed(String accountId, DownloadWish before, DownloadWish after) {
    bool isForNight(BaseItemDto title) => TitleCopy.of(title.mediaSources.first)?.night != null;
    final nights = {...before.titles.where(isForNight).map((title) => title.id)};
    final freed = after.titles.where((title) => nights.contains(title.id) && !isForNight(title));
    final serverId = _accounts.find(accountId)?.serverId;
    return serverId == null
        ? const {}
        : {...freed.map((title) => nameOfFile(title, serverId: serverId)).where((name) => !isOnDevice(name))};
  }

  /// [wish] of [person] with those files of the same one [before] that play until there are others.
  static DownloadWish _replace(PersonDownloads person, DownloadWish wish, {required DownloadWish before}) {
    final missing = _listMissing(person, wish);
    final here = {
      for (final title in [...before.replaced, ...before.titles])
        if (missing.contains(title.id) && person.findHere(title) != null) title.id: title,
    };
    return wish.copyWith(replaced: [...here.values]);
  }

  /// By their IDs.
  static Set<String> _listMissing(PersonDownloads person, DownloadWish wish) => {
    for (final title in wish.titles)
      if (person.findHere(title) == null) title.id!,
  };

  /// Forgets what was replaced as soon as the same title is here in another way.
  Future<void> _forgetReplaced() => _changeAll((account, wish) {
    if (wish.replaced.isEmpty) {
      return wish;
    }

    final missing = _listMissing(of(account), wish);
    final left = [...wish.replaced.where((title) => missing.contains(title.id))];
    return left.length == wish.replaced.length ? wish : wish.copyWith(replaced: left);
  });

  /// Makes something else of the wishes for which [change] does not return the same.
  Future<void> _changeAll(DownloadWish Function(Account account, DownloadWish wish) change) async {
    for (final MapEntry(key: accountId, value: wishes) in _wishes.entries) {
      final account = _accounts.find(accountId);
      if (account == null) {
        continue;
      }

      for (final (place, wish) in [...wishes.indexed]) {
        final changed = change(account, wish);
        if (!identical(changed, wish)) {
          await _writeWish(accountId, changed);
          wishes[place] = changed;
        }
      }
    }
  }

  void _recallMade() {
    for (final MapEntry(key: accountId, value: wishes) in _wishes.entries) {
      final serverId = _accounts.find(accountId)?.serverId;
      for (final title in wishes.expand((wish) => wish.titles)) {
        if (TitleCopy.of(title.mediaSources.first)?.made case final StreamFacts made when serverId != null) {
          _made[nameOfFile(title, serverId: serverId)] = made;
        }
      }
    }
  }

  /// [title] with what came of its copy, whoever had that fetched.
  BaseItemDto _describeMade(String serverId, BaseItemDto title) {
    final file = title.mediaSources.firstOrNull;
    final copy = file == null ? null : TitleCopy.of(file);
    final made = copy == null ? null : _made[nameOfFile(title, serverId: serverId)];
    return made == null || made == copy!.made ? title : withFile(title, copy.withMade(made).describe(file!));
  }

  /// Takes down with each title what really came of it.
  Future<void> _keepMade() => _add(() async {
    await _changeAll((account, wish) => wish.map((title) => _describeMade(account.serverId, title)));
    revision.value++;
  });

  Future<void> drop(String accountId, Set<String> keys) => _add(() async {
    _wishes[accountId]?.removeWhere((wish) => keys.contains(wish.key));
    await _settle();
  });

  /// Looks again at what there is, after a card was put into the device or taken out. What was on that comes back with it,
  /// and nobody fetches it meanwhile, wherever files go by now.
  Future<void> recount() => _add(() async {
    final present = await _folder.list();
    _present
      ..clear()
      ..addAll(present);
    _away
      ..clear()
      ..addAll(_folder.away);
    _reports.removeWhere((name, report) => report.phase == FetchPhase.done && !present.containsKey(name));
    await _settle();
    await _fetcher.retry();
  });

  /// Throws away what nobody here wants, and has everything else fetched.
  Future<void> settle() => _add(_settle);

  /// The same once a server has [made] something beforehand, with what came of that, or will not do so any more.
  Future<void> settleNights(Map<String, StreamFacts> made) => _add(() async {
    if (made.entries.any((entry) => _made[entry.key] != entry.value)) {
      _made.addAll(made);
      await _changeAll((account, wish) => wish.map((title) => _describeMade(account.serverId, title)));
    }
    await _settle();
  });

  /// Files with these [names] that a server has made just now, or does not make any more, so that they come. They are [unseen]
  /// unless somebody looks, or the same one comes already for somebody who did not want to wait.
  Future<void> noteUnseen(Set<String> names) async {
    if (!isSeen()) {
      await _unseen.write(unseen.union(names.difference(_onTheirWay)));
    }
  }

  /// Somebody looks at the app. What is still on its way comes like everything else from then on.
  Future<void> see() async {
    if (unseen.isEmpty) {
      return;
    }

    await _keepUnseen(const {});
    if (_isOpen) {
      await settle();
    }
  }

  /// Only what is among these [names] is still unseen.
  Future<void> _keepUnseen(Set<String> names) async {
    await _unseen.write(unseen.intersection(names));
    await _announced.write(_announced.names.intersection(unseen));
  }

  /// When it is worth asking servers next while nobody looks at the app, see [PersonDownloads.findNextNight].
  DateTime? findNextNight() {
    final next = _listPeople().map((person) => person.findNextNight()?.millisecondsSinceEpoch).nonNulls;
    if (next.isEmpty) {
      return null;
    }

    final step = nightAskStep.inMilliseconds;
    return DateTime.fromMillisecondsSinceEpoch((next.reduce(min) / step).ceil() * step);
  }

  /// Whether servers make anything for people here while nobody watches.
  bool get hasNights => _listPeople().any((person) => person.hasNights);

  /// Asks servers how it stands with that.
  Future<void> askNights() => Future.wait([
    for (final person in _listPeople())
      if (person.hasNights) person.askNights(),
  ]);

  Iterable<PersonDownloads> _listPeople() => [..._accounts.all.value.map(of)];

  Future<void> _settle() async {
    _wishes.removeWhere((accountId, _) => _accounts.find(accountId) == null);
    _people.removeWhere((accountId, _) => _accounts.find(accountId) == null);
    recountUntold();
    await _forgetReplaced();
    _asked = _listAsked();
    final orders = _listOrders();
    // What the server makes beforehand by now may have been on its way.
    _reports.removeWhere((name, _) => orders.containsKey(name) && orders[name] == null && !isHere(name));
    _costly = {
      for (final MapEntry(key: name, value: order) in orders.entries)
        if (order?.mayCost ?? false) name,
    };
    final named = {
      for (final MapEntry(key: accountId, value: wishes) in _wishes.entries)
        for (final wish in wishes) ...[_nameOfWish(accountId, wish), ..._listReplaced(accountId, wish)],
      ...orders.keys,
    };
    await _keepUnseen(named);
    // Nothing plays from a file that is about to go.
    final unnamed = _forgetOthers(named);
    revision.value++;
    // What is not wanted any more makes room for the rest.
    await _deleteAll(unnamed);
    bool isMissing(String name) => !isHere(name) && !_away.contains(name);
    final wanted = [...orders.entries.where((entry) => isMissing(entry.key)).map((entry) => entry.value).nonNulls];
    _onTheirWay = {for (final order in wanted) order.name};
    await _fetcher.want(wanted);
    // Some may have become whole before they were stopped.
    await _deleteAll(_forgetOthers(named));
    // Nobody has to wait until it is tried again by itself.
    if (_listStopped(FetchProblem.noRoom) case final names when names.isNotEmpty && unnamed.isNotEmpty) {
      await retry(names: names);
    }
    // How much there is of those whose turn comes later nobody would hear otherwise.
    (await _fetcher.recall()).forEach(_note);
    progress.value++;
    _tellNights();
  }

  void _tellNights() => _listPeople().forEach((person) => person.tellNights());

  /// Which files are here that are not [named]. From then on they are not. Those that are not whole are the business of
  /// who fetches them.
  List<String> _forgetOthers(Set<String> named) {
    final others = [
      ..._present.keys.where((name) => !named.contains(name) && !name.endsWith(unfinishedEnding)),
      ..._away.difference(named),
    ];
    others.forEach(_present.remove);
    _away.removeAll(others);
    _reports.removeWhere((name, _) => !named.contains(name));
    _pace.removeWhere((name, _) => !named.contains(name));
    _made.removeWhere((name, _) => !named.contains(name));
    return others;
  }

  Future<void> _deleteHere(Set<String> names) => _deleteAll([...names.where((name) => _present.remove(name) != null)]);

  Future<void> _deleteAll(List<String> names) async {
    for (final name in names) {
      await _folder.delete(name);
    }
  }

  /// The names of all that belongs to what plays until there is something else.
  Iterable<String> _listReplaced(String accountId, DownloadWish wish) {
    final serverId = _accounts.find(accountId)!.serverId;
    return wish.replaced.expand(
      (title) => [
        nameOfFile(title, serverId: serverId),
        for (final uri in listExtras(_clientOf(accountId)!, title)) nameOfCopy(uri, serverId: serverId)!,
      ],
    );
  }

  /// The files of all titles that somebody pressed for, by their names.
  Set<String> _listAsked() => {
    for (final MapEntry(key: accountId, value: wishes) in _wishes.entries)
      for (final wish in wishes.where((wish) => !wish.isPaused))
        for (final title in wish.titles.where((title) => !wish.unasked.contains(title.id)))
          nameOfFile(title, serverId: _accounts.find(accountId)!.serverId),
  };

  /// Every file that belongs to a wish, by its name. What somebody pressed for goes first, and then it is in the order of the
  /// wishes, whoever they are from. Null for what cannot be asked for, because the server has signed that person out.
  Map<String, FetchOrder?> _listOrders() {
    final held = isSeen() || mayLoadUnseen() ? const <String>{} : unseen;
    final all = [
      for (final MapEntry(key: accountId, value: wishes) in _wishes.entries)
        for (final wish in wishes) (accountId: accountId, wish: wish),
    ]..sort((a, b) => a.wish.addedAt.compareTo(b.wish.addedAt));
    final orders = <String, FetchOrder?>{};
    for (final (:accountId, :wish) in all) {
      final client = _clientOf(accountId)!;
      final account = _accounts.find(accountId)!;
      final serverId = account.serverId;
      void add(
        String name,
        Uri uri, {
        required FetchLane lane,
        bool isAsked = true,
        int? size,
        String? edition,
        TitleCopy? copy,
        FileOriginal? original,
      }) {
        final known = orders[name];
        // Whoever was first says where it comes from. The server may have made it for one of them already.
        orders[name] = client.token == null
            ? known
            : FetchOrder(
                name: name,
                uri: known?.uri ?? uri,
                authorization: known?.authorization ?? client.authorization,
                lane: lane,
                size: known == null ? size : known.size,
                edition: known == null ? edition : known.edition,
                mayCost: mayCost(wish) || (known?.mayCost ?? false),
                isPaused: (wish.isPaused || held.contains(name)) && (known?.isPaused ?? true),
                isAsked: isAsked || (known?.isAsked ?? false),
                isInPieces: known?.isInPieces ?? copy != null,
                about: known == null ? copy?.size : known.about,
                original: known == null ? original : known.original,
              );
      }

      void addExtras(Iterable<Uri> extras, {bool isAsked = true}) {
        for (final uri in extras) {
          add(
            nameOfCopy(uri, serverId: serverId)!,
            uri,
            lane: FetchLane.extras,
            isAsked: isAsked,
          );
        }
      }

      for (final item in [?wish.holder, ...wish.parents]) {
        addExtras(listPictures(client, item));
      }
      for (final title in wish.titles) {
        final file = title.mediaSources.first;
        final copy = TitleCopy.of(file);
        final name = nameOfFile(title, serverId: serverId);
        final isAsked = _asked.contains(name) || unseen.contains(name);
        final night = copy?.night == null ? null : of(account).findNight(name);
        if (copy?.night == null) {
          add(
            name,
            copy == null
                ? client.library.getDownloadUri(itemId: file.id!)
                : client.resolve(copy.recipe, {'DeviceId': '${client.identity.deviceId}$_ofCopies'}),
            lane: laneOf(title),
            isAsked: isAsked,
            size: copy == null ? file.size : null,
            copy: copy,
            original: switch (file.size) {
              final int size when copy != null => (uri: client.library.getFileUri(itemId: file.id!), size: size),
              _ => null,
            },
          );
        } else if (night != null && night.state == NightState.made) {
          add(
            name,
            NightOrders.locate(client, night),
            lane: laneOf(title),
            isAsked: isAsked,
            size: night.size,
            edition: switch (night.edition) {
              final String edition => cleanName(edition),
              null => null,
            },
          );
        } else if (night?.state.hasWayOut ?? true) {
          // Nothing is kept here for whoever may not have it any more.
          orders.putIfAbsent(name, () => null);
        }
        addExtras(listExtras(client, title), isAsked: isAsked);
      }
    }
    return {
      for (final isTurn in [true, false])
        for (final MapEntry(key: name, value: order) in orders.entries)
          if ((order?.isAsked ?? true) == isTurn) name: order,
    };
  }

  /// Null for someone who is not on this device any more.
  JellyfinClient? _clientOf(String accountId) {
    final account = _accounts.find(accountId);
    final addresses = _accounts.addressesOf(account?.serverId ?? '');
    if (account == null || addresses == null) {
      return null;
    }

    if (_servers.add(account.serverId)) {
      // What is on its way comes from there from then on.
      addresses.all.listen((_) => settle().ignore());
    }
    return _newClient(addresses, token: account.token);
  }

  /// By the ID of their account, out of all files that are [present].
  Future<Map<String, List<DownloadWish>>> _readWishes(Map<String, int> present) async {
    final files = await Future.wait([
      for (final MapEntry(key: name, value: size) in present.entries)
        if (name.startsWith(_wishPrefix)) _folder.read(name, 0, size),
    ]);
    final bytes = files.fold(0, (sum, file) => sum + file.length);
    final found = <String, List<DownloadWish>>{};
    for (final (:accountId, :wish, :error) in await _background.runHeavy(bytes, () => [...files.map(_parseWish)])) {
      if (error != null) {
        // One less is better than none. What belongs to it goes, or nobody would ever find it.
        _logger.error('A wish cannot be read', error);
        continue;
      }

      (found[accountId!] ??= []).add(wish!);
    }
    for (final wishes in found.values) {
      wishes.sort((a, b) => a.addedAt.compareTo(b.addedAt));
    }
    return found;
  }

  static ({String? accountId, DownloadWish? wish, String? error}) _parseWish(Uint8List file) {
    try {
      final json = jsonDecode(utf8.decode(file)) as Map<String, Object?>;
      return (
        accountId: json['account']! as String,
        wish: DownloadWish.fromJson(json['wish']! as Map<String, Object?>),
        error: null,
      );
    } on Object catch (error) {
      return (accountId: null, wish: null, error: '$error');
    }
  }

  Future<void> _writeWish(String accountId, DownloadWish wish) async {
    final name = _nameOfWish(accountId, wish);
    final bytes = utf8.encode(jsonEncode({'account': accountId, 'wish': wish.toJson()}));
    await _folder.write(name, bytes);
    _present[name] = bytes.length;
  }

  static String _nameOfWish(String accountId, DownloadWish wish) =>
      '$_wishPrefix${accountId.replaceAll('/', '-')}-${wish.key}.json';

  void _onReport(FetchReport report) {
    _note(report);
    if (report.phase == FetchPhase.done) {
      revision.value++;
    }
    if (report.made case final StreamFacts made when made != _made[report.name]) {
      _made[report.name] = made;
      _keepMade().ignore();
    }
    if (report.phase == FetchPhase.done &&
        _wishes.values.expand((wishes) => wishes).any((wish) => wish.replaced.isNotEmpty)) {
      settle().ignore();
    }
    progress.value++;
    if (report.problem == FetchProblem.changed) {
      unawaited(refresh());
    } else {
      _onNightReport(report);
    }
  }

  /// What a server says of a file that it has made beforehand, and does not hand out.
  static const _nightProblems = {FetchProblem.serverAway, FetchProblem.notAllowed, FetchProblem.gone};

  /// The server need not keep what is here. It may have lost what it does not hand out, and make it anew.
  void _onNightReport(FetchReport report) {
    if (report.phase == FetchPhase.done) {
      return _tellNights();
    }

    if (_nightProblems.contains(report.problem)) {
      _listPeople()
          .where((person) => person.findNight(report.name) != null)
          .forEach((person) => person.askNights().ignore());
    }
  }

  /// See [PersonDownloads.refresh]. For everyone, because nobody else tells the server what they have watched, and that
  /// may be of something that is not here any more. That comes first: a device may give the app no more than a moment.
  Future<void> refresh() async {
    final people = await Future.wait([
      for (final person in _accounts.all.value.map(of).toList())
        person.tell().then((isHeard) => (person, isHeard: isHeard)),
    ]);
    for (final (person, :isHeard) in people) {
      if (isHeard) {
        await person.compare();
      }
    }
  }

  /// How long the rest of these files takes when they go on as they do. Null while nobody can tell.
  Duration? getTimeLeft(Iterable<String> names, {required int missing}) {
    final speed = names.map(_speedOf).fold(0.0, (sum, speed) => sum + speed);
    return speed <= 0 ? null : Duration(milliseconds: (missing / speed).round());
  }

  /// In bytes a millisecond.
  double _speedOf(String name) {
    final pace = _pace[name];
    if (pace == null) {
      return 0;
    }

    final span = pace.last.at.difference(pace.first.at);
    return span < fetchPaceLeast ? 0 : (pace.last.received - pace.first.received) / span.inMilliseconds;
  }

  void _notePace(FetchReport report) {
    final pace = _pace[report.name] ?? [];
    final isGoingOn = pace.isEmpty || report.received >= pace.last.received;
    if (report.phase != FetchPhase.running || !isGoingOn) {
      _pace.remove(report.name);
      return;
    }

    final now = _now();
    // A server that converts slowly may take longer than that for one piece.
    final old = pace.lastIndexWhere((mark) => now.difference(mark.at) > fetchPaceSpan);
    _pace[report.name] = pace
      ..removeRange(0, max(0, old))
      ..add((at: now, received: report.received));
  }

  void _note(FetchReport report) {
    _reports[report.name] = report;
    _notePace(report);
    if (report.phase == FetchPhase.done) {
      _present[report.name] = report.received;
    }
  }

  Future<void> _add(Future<void> Function() work) {
    final done = _work.then<void>((_) async {
      await _makeOpen();
      await work();
    });
    _work = done.onError((error, stack) => _logger.error('The folder failed', error, stack));
    return done;
  }
}

/// The names of files, for longer than the app runs.
class _KeptNames {
  _KeptNames(this._store, this._key);

  static const _gap = '\n';

  final KeyValueStore _store;
  final String _key;
  late var names = {...?_store.read(_key)?.split(_gap)}..remove('');

  Future<void> write(Set<String> names) async {
    if (names.length != this.names.length || !this.names.containsAll(names)) {
      this.names = names;
      await _store.write(_key, names.isEmpty ? null : names.join(_gap));
    }
  }
}
