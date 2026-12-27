import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/profile.dart';
import '../background.dart';
import '../constants.dart';
import '../observable.dart';
import '../portions.dart';
import '../ports.dart';
import 'name_index.dart';

/// Signs that a server puts in front of a number so that 2 comes before 10.
final _padding = RegExp(r'(?<!\d)0+(?=\d)');

/// What the server finds in each kind of library, and in one of mixed content. Whatever has thousands of parts with names
/// of their own is left to the server, such as series with their episodes.
const _kinds = {
  CollectionType.movies: [BaseItemKind.movie],
  CollectionType.tvshows: [BaseItemKind.series],
  CollectionType.boxsets: [BaseItemKind.boxSet],
  CollectionType.playlists: [BaseItemKind.playlist],
  CollectionType.music: [BaseItemKind.musicArtist, BaseItemKind.musicAlbum],
  CollectionType.musicvideos: [BaseItemKind.musicVideo],
  CollectionType.books: [BaseItemKind.book],
  CollectionType.unknown: [BaseItemKind.movie, BaseItemKind.series],
  null: [BaseItemKind.movie, BaseItemKind.series],
};

/// The names of all that one person has on a server, on this device. So what somebody types finds something with every
/// press, before the server is asked.
///
/// They come while nothing else is to be done, stay in a file of this person's own, and count for what they are allowed
/// to see at that moment.
class TitleNames {
  TitleNames({
    required JellyfinClient client,
    required SpareFiles files,
    required String accountId,
    required Profile profile,
    required bool Function() isKnown,
    required DateTime Function() now,
    required Logger logger,
  }) : _client = client,
       _files = files,
       _file = fileOf(accountId),
       _profile = profile,
       _isKnown = isKnown,
       _now = now,
       _logger = logger;

  final JellyfinClient _client;
  final SpareFiles _files;
  final String _file;
  final Profile _profile;

  /// Whether the person is still on this device. If not, nothing of theirs may come back to it.
  final bool Function() _isKnown;

  final DateTime Function() _now;
  final Logger _logger;

  /// Changes with [index].
  final revision = Observable(0);
  NameIndex? _index;

  String? _limit;

  /// When the server last said who this person is.
  DateTime? _knownAt;

  /// When it last said what is new.
  DateTime? _checkedAt;
  bool _isRecalled = false;
  bool _isRunning = false;
  bool _isWanted = false;
  bool _isChanged = false;

  /// Whether very many titles are on their way to the server, as when it reads a new library.
  bool _isFlooded = false;
  void Function()? _stop;
  late bool Function() _isBusy;
  Timer? _timer;

  /// Changes of [_index] one after the other, so that none undoes another.
  Future<void> _changes = Future.value();

  static String fileOf(String accountId) => accountId.replaceAll('/', '-');

  /// All that decides what this person can see. Null while that is not known.
  String? get limit => _limit;

  /// Null until they are there, and for as long as nobody knows what this person may see.
  NameIndex? get index => _limit != null && _limit == _index?.header.limit ? _index : null;

  /// Whether something may be kept from this person. Then nothing shows a name that the server has not named again.
  bool get isGuarded => switch (_profile.policy) {
    final UserPolicy policy => policy.hidesTitles || policy.libraryLimit != null,
    null => true,
  };

  /// For as long as this person is here. Whatever is not on the way yet waits while the app [isBusy] with a video, or
  /// nobody sees it.
  void start({required bool Function() isBusy}) {
    _isBusy = isBusy;
    _stop = _profile.user.listen((_) => _onPerson());
    if (_profile.policy != null) {
      _onPerson();
    }
    _plan(namesDelay);
  }

  void stop() {
    _stop?.call();
    _stop = null;
    _timer?.cancel();
  }

  /// Somebody is about to search, so they have waited for long enough.
  void want() {
    if (_knownAt == null || _isPast(_knownAt!, namesInterval)) {
      // The server says when somebody may see less than before, but not to an app that was asleep.
      unawaited(_profile.reload());
    }
    _isWanted = true;
    unawaited(_renew());
  }

  /// Titles came or went.
  void noteChange() {
    if (!_isChanged) {
      _isChanged = true;
      _planSoon();
    }
  }

  /// The server no longer has these for this person.
  Future<void> forget(Set<String> ids) async {
    if (ids.isNotEmpty) {
      await _change((known) => (NameIndexBuilder(known)..addAll(known, without: ids)).pack(known.header));
    }
  }

  String? _describeLimit() => switch (_profile.policy) {
    final UserPolicy policy => jsonEncode([
      policy.isAdministrator,
      policy.maxParentalRating,
      policy.maxParentalSubRating,
      for (final list in [policy.blockedTags, policy.allowedTags, policy.blockedMediaFolders, policy.blockedChannels])
        [...list]..sort(),
      [for (final item in policy.blockUnratedItems) item.value]..sort(),
      policy.libraryLimit,
      if (!(policy.enableAllChannels ?? true)) [...policy.enabledChannels]..sort(),
      policy.enableLiveTvAccess,
    ]),
    null => null,
  };

  void _onPerson() {
    _knownAt = _now();
    final limit = _describeLimit();
    if (limit != _limit) {
      _limit = limit;
      revision.value++;
      _isWanted ? unawaited(_renew()) : _plan(namesDelay);
    }
  }

  void _plan(Duration delay) {
    _timer?.cancel();
    if (_stop != null) {
      _timer = Timer(delay, () => unawaited(_renew()));
    }
  }

  bool _isPast(DateTime time, Duration duration) {
    final age = _now().difference(time);
    // A clock may have been set back.
    return age.isNegative || age > duration;
  }

  /// Brings what is missing. Whatever fails is tried again later, and until then there is the search of the server.
  Future<void> _renew() async {
    final limit = _limit;
    if (_isRunning || _stop == null || limit == null) {
      return;
    }

    _isRunning = true;
    var next = namesLife;
    try {
      await _recall();
      if (await _untilFree(limit)) {
        await _load(limit);
      }
    } on Exception catch (error, stack) {
      _logger.error('Could not get the names of the titles', error, stack);
      next = namesInterval;
    }
    _isRunning = false;
    if (_limit != limit) {
      return _renew();
    }

    _isWanted = false;
    _isChanged ? _planSoon() : _plan(next);
  }

  void _planSoon() => _plan(_isFlooded ? namesInterval : namesDelay);

  /// What was kept the last time.
  Future<void> _recall() async {
    if (_isRecalled) {
      return;
    }

    _isRecalled = true;
    if (await _files.read(_file) case final bytes?) {
      await _show(bytes);
      _checkedAt = _index?.header.checkedAt;
    }
  }

  /// Also after somebody was about to search, because they may have gone on to a film since. Returns whether what goes by
  /// this [limit] still counts.
  Future<bool> _untilFree(String limit) async {
    while (_isBusy() && _stop != null) {
      await Future<void>.delayed(namesPause);
    }
    return _stop != null && _limit == limit;
  }

  Future<void> _load(String limit) async {
    final at = _now();
    final known = index;
    final isOld = known == null || _isPast(known.header.loadedAt, namesLife);
    if (!isOld && !_isChanged && !_isPast(_checkedAt!, namesInterval)) {
      return;
    }

    _isChanged = false;
    final views = (await _client.userView.getUserViews(includeHidden: true)).items;
    _isFlooded = !isOld && !await _addNew(known, views, limit: limit, at: at);
    if (isOld || _isFlooded) {
      await _loadAll(views, limit: limit, at: at);
    }
  }

  Future<void> _loadAll(List<BaseItemDto> views, {required String limit, required DateTime at}) async {
    final builder = NameIndexBuilder();
    for (final view in views) {
      builder.beginList();
      await for (final items in _pagesOf(view)) {
        await _read(items, view, into: builder);
        if (!await _untilFree(limit)) {
          return;
        }

        if (builder.length >= namesLimit) {
          break;
        }
      }
    }
    _checkedAt = at;
    await _keep(() => builder.pack(NamesHeader(limit: limit, loadedAt: at, checkedAt: at)));
  }

  /// Returns false when so much is new that all of it has to come again.
  Future<bool> _addNew(NameIndex old, List<BaseItemDto> views, {required String limit, required DateTime at}) async {
    final since = _checkedAt!.subtract(namesOverlap);
    final builder = NameIndexBuilder(old)..beginList();
    final ids = <String>{};
    for (final view in views) {
      final items = await _pagesOf(view, since: since).firstWhere((_) => true, orElse: () => const []);
      if (items.length >= namesPerRequest) {
        return false;
      }

      await _read(items, view, into: builder);
      ids.addAll(items.map((item) => item.id!));
      if (!await _untilFree(limit)) {
        return true;
      }
    }
    _checkedAt = at;
    if (ids.isNotEmpty) {
      await _change((known) {
        final NamesHeader(:limit, :loadedAt) = known.header;
        builder.addAll(known, without: ids);
        return builder.pack(NamesHeader(limit: limit, loadedAt: loadedAt, checkedAt: at));
      });
    }
    return true;
  }

  /// All titles of one library that people know by a name, the most played first. With [since] only what is new, but no
  /// channels, which the server does not tell apart by that.
  Stream<List<BaseItemDto>> _pagesOf(BaseItemDto view, {DateTime? since}) async* {
    if (view.collectionType == CollectionType.livetv) {
      if (since == null) {
        final channels = await _client.liveTv.getLiveTvChannels(enableImages: false, enableUserData: false);
        yield channels.items;
      }
      return;
    }

    final kinds = _kinds[view.collectionType];
    if (kinds == null) {
      return;
    }

    var start = 0;
    while (true) {
      final items = (await _client.library.getItems(
        parentId: view.id,
        recursive: true,
        includeItemTypes: kinds,
        collapseBoxSetItems: false,
        minDateLastSaved: since,
        // A server does not count how often a series was played.
        sortBy: [
          kinds.contains(BaseItemKind.series) ? ItemSortBy.seriesDatePlayed : ItemSortBy.playCount,
          ItemSortBy.dateCreated,
          ItemSortBy.sortName,
        ],
        sortOrder: const [SortOrder.descending, SortOrder.descending, SortOrder.ascending],
        fields: const [ItemFields.originalTitle, ItemFields.sortName],
        enableImages: false,
        enableUserData: false,
        enableTotalRecordCount: false,
        startIndex: start,
        limit: namesPerRequest,
      )).items;
      yield items;
      start += items.length;
      if (items.length < namesPerRequest) {
        return;
      }
    }
  }

  /// In portions, because the TV has something to draw meanwhile.
  Future<void> _read(List<BaseItemDto> items, BaseItemDto view, {required NameIndexBuilder into}) async {
    for (final portion in portionsOf(items, namesAtOnce)) {
      for (final item in portion) {
        into.add(
          NamedTitle(
            id: item.id!,
            name: item.name ?? '',
            kind: item.type!,
            year: item.productionYear,
            libraryId: view.id,
          ),
          otherNames: [?item.originalTitle, ?item.sortName?.replaceAll(_padding, '')],
        );
      }
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// Unless they no longer count by then.
  Future<void> _change(Uint8List Function(NameIndex known) pack) => _keep(() => index == null ? null : pack(index!));

  Future<void> _keep(Uint8List? Function() pack) => _changes = _changes.then((_) async {
    if (pack() case final Uint8List bytes) {
      await _show(bytes);
      if (_isKnown()) {
        await _files.write(_file, bytes);
      }
    }
  });

  Future<void> _show(Uint8List bytes) async {
    _index = await _open(bytes);
    revision.value++;
  }

  static Future<NameIndex?> _open(Uint8List bytes) => runHeavy(bytes.length, () => NameIndex.read(bytes));
}
