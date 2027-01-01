import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../portions.dart';
import 'item_source.dart';
import 'library.dart';
import 'paged_list.dart';

enum PlaylistRight { none, view, edit }

/// What someone may do with a playlist, and who else can see it.
class PlaylistAccess {
  const PlaylistAccess({this.canEdit = false, this.isOwner = false, this.isPublic = false, this.shares = const []});

  final bool canEdit;

  /// Only the owner may share it with people one by one.
  final bool isOwner;

  /// Everyone on the server can see it.
  final bool isPublic;
  final List<PlaylistUserPermissions> shares;

  /// What one person can have. What everyone can see, each of them can too.
  List<PlaylistRight> get rights => isPublic ? const [PlaylistRight.view, PlaylistRight.edit] : PlaylistRight.values;

  PlaylistRight rightOf(String userId) {
    final share = shares.where((share) => share.userId == userId).firstOrNull;
    return share == null ? rights.first : ((share.canEdit ?? false) ? PlaylistRight.edit : PlaylistRight.view);
  }
}

/// Playlists and what is in them. Whoever made one decides who else may see or change it.
class Playlists {
  Playlists({required JellyfinClient client, required Library library, required String userId})
    : _client = client,
      _library = library,
      _userId = userId;

  final JellyfinClient _client;
  final Library _library;
  final String _userId;

  /// The ones this person may add to. The server only says so one at a time.
  Future<List<BaseItemDto>> getEditable() async {
    final all = (await _client.library.getItems(
      includeItemTypes: [BaseItemKind.playlist],
      recursive: true,
      sortBy: [ItemSortBy.sortName],
    )).items;
    final rights = <bool>[];
    while (rights.length < all.length) {
      final next = all.skip(rights.length).take(playlistRequestLimit);
      rights.addAll(await Future.wait([for (final playlist in next) _canEdit(playlist.id!)]));
    }
    return [
      for (final (index, playlist) in all.indexed)
        if (rights[index]) playlist,
    ];
  }

  Future<PlaylistAccess> getAccess(String id) async {
    final canEdit = await _canEdit(id);
    if (!canEdit) {
      return const PlaylistAccess();
    }

    final playlist = await _client.playlist.getPlaylist(playlistId: id);
    return PlaylistAccess(
      canEdit: true,
      isOwner: await _isOwner(id),
      isPublic: playlist.openAccess ?? false,
      shares: playlist.shares,
    );
  }

  PagedList<BaseItemDto> entries(String id) => PagedList(
    pageSize: pageSize,
    load: (start, limit) async {
      final page = await _client.playlist.getPlaylistItems(
        playlistId: id,
        startIndex: start,
        limit: limit,
        fields: cardFields,
        enableImageTypes: cardImages,
        imageTypeLimit: 1,
      );
      return (items: page.items, total: page.totalRecordCount ?? page.items.length);
    },
  );

  /// Private until its owner says otherwise.
  Future<String> create(String name, {List<String> itemIds = const []}) async {
    final created = await _client.playlist.createPlaylist(
      body: CreatePlaylistDto.of(name: name, ids: itemIds, userId: _userId, isPublic: false),
    );
    _library.markChanged();
    return created.id!;
  }

  Future<void> add(String id, List<String> itemIds) => _change(() async {
    for (final ids in portionsOf(itemIds, idsPerRequest)) {
      await _client.playlist.addItemToPlaylist(playlistId: id, ids: ids, userId: _userId);
    }
  });

  Future<void> rename(String id, String name) => _update(id, UpdatePlaylistDto.of(name: name));

  Future<void> setPublic(String id, {required bool isPublic}) => _update(id, UpdatePlaylistDto.of(isPublic: isPublic));

  /// Everyone a playlist can be shared with.
  Future<List<UserDto>> getPeople() async => [
    ...(await _client.user.getUsers()).where((person) => person.id != _userId),
  ];

  /// Written as a whole, because the server fails when asked to add one person to a private playlist.
  Future<void> share(String id, {required String userId, required PlaylistRight right}) async {
    final playlist = await _client.playlist.getPlaylist(playlistId: id);
    return _update(
      id,
      UpdatePlaylistDto.of(
        users: [
          ...playlist.shares.where((share) => share.userId != userId),
          if (right != PlaylistRight.none)
            PlaylistUserPermissions.of(userId: userId, canEdit: right == PlaylistRight.edit),
        ],
      ),
    );
  }

  /// Takes out the entry at [index], which holds this item.
  Future<void> remove(String id, {required String itemId, required int index}) => _change(() async {
    final order = await _getOrder(id);
    if (order.isOnce(itemId)) {
      return _client.playlist.removeItemFromPlaylist(playlistId: id, entryIds: [itemId]);
    }

    if (order.find(itemId, near: index) case final int found) {
      await _changeOrder(id, itemId, order, [...order.ids]..removeAt(order.seen[found]));
    }
  });

  /// Takes out every entry with one of these titles.
  Future<void> removeAll(String id, List<String> itemIds) => _change(() async {
    for (final ids in portionsOf(itemIds, idsPerRequest)) {
      await _client.playlist.removeItemFromPlaylist(playlistId: id, entryIds: ids);
    }
  });

  /// The server names entries after their item. It takes the first one with that name for the one to move, and
  /// also for the one to put it behind.
  Future<void> move(String id, {required String itemId, required int from, required int to}) => _change(() async {
    final order = await _getOrder(id);
    final found = order.find(itemId, near: from);
    final target = min(to, order.seen.length - 1);
    if (found == null || found == target) {
      return;
    }

    final neighbour = order.seen[max(target - 1, 0)];
    if (!order.isOnce(itemId) || order.ids.indexOf(order.ids[neighbour]) != neighbour) {
      final ids = [...order.ids]
        ..removeAt(order.seen[found])
        ..insert(order.seen[target], itemId);
      return _changeOrder(id, itemId, order, ids);
    }

    // On its way down past hidden entries, each request brings it past only one of them.
    final steps = target > found ? order.seen[target] - neighbour : 1;
    for (var step = 0; step < steps; step++) {
      await _client.playlist.moveItem(playlistId: id, itemId: itemId, newIndex: target);
    }
  });

  /// Writes the whole list in one request where nothing in it is hidden: what is taken out first and put in again later
  /// is gone for good when the app is closed in between.
  Future<void> _changeOrder(String id, String itemId, _Order order, List<String> ids) async {
    // Replacing the list would remove titles the editor cannot see, even for other people.
    if (order.canReplace) {
      return _client.playlist.updatePlaylist(
        playlistId: id,
        body: UpdatePlaylistDto.of(ids: ids),
      );
    }

    // With nothing left in it that they may see, the playlist is gone for them, and nothing could be put in again.
    if (order.seen.every((place) => order.ids[place] == itemId)) {
      throw const RequestRejected(403, 'the only title someone sees');
    }

    // Every copy is taken out, and each is put in again where it belongs. Jellyfin 10.11 puts everything at the end, but
    // there a playlist cannot hold the same title twice either.
    await _client.playlist.removeItemFromPlaylist(playlistId: id, entryIds: [itemId]);
    for (final (position, other) in ids.indexed) {
      if (other == itemId) {
        await _putBack(id, itemId, position);
      }
    }
  }

  /// Does not give up at once when the server is lost, because until this is done the entry is in no list at all.
  Future<void> _putBack(String id, String itemId, int position) async {
    Future<void> add() =>
        _client.playlist.addItemToPlaylist(playlistId: id, ids: [itemId], position: position, userId: _userId);
    for (final delay in reconnectDelays) {
      try {
        return await add();
      } on ServerUnreachable {
        await Future<void>.delayed(delay);
      }
    }
    return add();
  }

  Future<_Order> _getOrder(String id) async {
    final ids = (await _client.playlist.getPlaylist(playlistId: id)).itemIds;
    final count = (await _client.playlist.getPlaylistItems(playlistId: id, limit: 0)).totalRecordCount;
    if (count == ids.length) {
      return _Order(ids, [for (var place = 0; place < ids.length; place++) place], canReplace: true);
    }

    final page = await _client.playlist.getPlaylistItems(playlistId: id, enableImages: false, enableUserData: false);
    final visible = {for (final entry in page.items) entry.id};
    return _Order(ids, [
      for (final (place, itemId) in ids.indexed)
        if (visible.contains(itemId)) place,
    ]);
  }

  Future<void> _update(String id, UpdatePlaylistDto change) =>
      _change(() => _client.playlist.updatePlaylist(playlistId: id, body: change));

  /// Also looks again after a failure, which can come after half of the change.
  Future<void> _change(Future<void> Function() change) async {
    try {
      await change();
    } finally {
      _library.markChanged();
    }
  }

  /// Not found means that the playlist can be seen but not changed.
  Future<bool> _canEdit(String id) async {
    try {
      return (await _client.playlist.getPlaylistUser(playlistId: id, userId: _userId)).canEdit ?? false;
    } on RequestRejected {
      return false;
    }
  }

  Future<bool> _isOwner(String id) async {
    try {
      await _client.playlist.getPlaylistUsers(playlistId: id);
      return true;
    } on RequestRejected {
      return false;
    }
  }
}

/// Everything in a playlist, also what this person may not see. The lists they get leave that out without a word.
class _Order {
  const _Order(this.ids, this.seen, {this.canReplace = false});

  final List<String> ids;

  /// Where in [ids] the entries are that they see.
  final List<int> seen;

  /// Seeing each distinct title does not tell us whether the number of entries still matches.
  final bool canReplace;

  bool isOnce(String itemId) => ids.indexOf(itemId) == ids.lastIndexOf(itemId);

  /// Which of the entries they see is this one. The one closest to where it was, as someone else may have changed
  /// the list meanwhile. Null when it is gone.
  int? find(String itemId, {required int near}) {
    int? found;
    for (final (index, place) in seen.indexed) {
      if (ids[place] == itemId && (found == null || (index - near).abs() < (found - near).abs())) {
        found = index;
      }
    }
    return found;
  }
}
