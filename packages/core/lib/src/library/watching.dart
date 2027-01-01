import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../limits/children.dart';
import '../observable.dart';
import '../plugin/plugin_answer.dart';
import '../plugin/server_plugin.dart';
import 'batch_editor.dart';
import 'item_abilities.dart';
import 'kept_rows.dart';
import 'shelf.dart';

/// What someone takes out of Continue watching and Next up, on the home screen and in each open library.
class Watching {
  Watching({
    required JellyfinClient client,
    required ServerPlugin plugin,
    required Shelves home,
    required KeptRows keptRows,
  }) : _client = client,
       _plugin = plugin,
       _keptRows = keptRows,
       _pages = {home};

  final JellyfinClient _client;
  final ServerPlugin _plugin;
  final KeptRows _keptRows;
  final Set<Shelves> _pages;

  /// Other lists such as the start page of a TV have their own copy.
  final revision = Observable(0);

  void Function() follow(Shelves page) {
    _pages.add(page);
    return () => _pages.remove(page);
  }

  Iterable<Shelf> get _rows => _pages.expand((page) => page.all).where((row) => row.isWatching);

  /// A started video can go from its own page too. A series counts by any of its episodes.
  bool canRemove(BaseItemDto item) {
    if (item.id == null || _plugin.offer(PluginFeature.watching).value == null) {
      return false;
    }
    if (item.type != BaseItemKind.series && !item.isVideo) {
      return false;
    }
    return item.isInProgress ||
        _rows.any((row) => row.items.value?.any((one) => one.id == item.id || one.seriesId == item.id) ?? false);
  }

  /// Takes [item] out. Where the server cannot keep the place in it, [forget] erases that instead, for one that somebody
  /// left halfway. Null when it is no longer [isWanted] once the server has said which.
  Future<({bool isKept, Undo? undo})?> takeOut(
    BaseItemDto item, {
    required bool Function() isWanted,
    Future<void> Function()? forget,
  }) async {
    final isKept = (item.isVideo || item.type == BaseItemKind.series) && await _plugin.confirms(PluginFeature.watching);
    if (!isWanted()) {
      return null;
    }

    if (isKept) {
      return (isKept: true, undo: await remove(item.id!));
    }

    if (forget == null) {
      throw const ChangedMeanwhile();
    }

    await forget();
    return (isKept: false, undo: null);
  }

  /// Never fall back to erasing a position when the plugin that offered to keep it goes away.
  Future<Undo?> remove(String id) async {
    final changed = await _change(id, remove: true);
    for (final row in _rows) {
      row.takeOut(id);
    }
    await _keptRows.takeOut(id);
    if (!changed) {
      return null;
    }
    return () async {
      await _change(id, remove: false);
      await Future.wait([for (final row in _rows) row.renew()]);
    };
  }

  Future<bool> _change(String id, {required bool remove}) async {
    try {
      final answer = await _client.send(
        remove ? 'PUT' : 'DELETE',
        '/everyfin/api/watching/1/removed/${Uri.encodeComponent(id)}',
      );
      if (answer is! Map<String, Object?> || answer['state'] != (remove ? 'removed' : 'restored')) {
        throw const FormatException('Unknown answer to a change in Continue watching');
      }
      revision.value++;
      return answer['changed'] == true;
    } on RequestRejected catch (error) {
      if (error.statusCode == 404) {
        unawaited(_plugin.ask());
      }
      rethrow;
    }
  }
}
