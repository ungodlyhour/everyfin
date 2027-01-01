import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:web/web.dart' as web;

typedef _Missed = ({web.Element place, Future<void> Function() bring});

/// Pictures that failed. Those for which the server could not be reached are asked for again once it can be, as by
/// ServerPicture in the client. An image does not say why it failed, so the first in line finds that out for all of them.
class MissedPictures {
  MissedPictures(this._network);

  final ApiTransport _network;
  final _missed = <_Missed>[];
  Timer? _next;

  /// Does [bring] later, as long as [place] is on the screen. That throws [ServerUnreachable] when it has to wait on.
  void add(web.Element place, Future<void> Function() bring) {
    _missed.add((place: place, bring: bring));
    _next ??= Timer(retryDelay, () => unawaited(_askAgain()));
  }

  Future<void> _askAgain() async {
    // Whoever has left the page does not wait for any.
    _missed.removeWhere((one) => !one.place.isConnected);
    while (_missed.isNotEmpty) {
      final (:place, :bring) = _missed.first;
      try {
        if (place.isConnected) await bring();
      } on ServerUnreachable {
        _next = Timer(retryDelay, () => unawaited(_askAgain()));
        return;
      }
      _missed.removeAt(0);
    }
    _next = null;
  }

  /// The browser keeps what comes for the image. Throws [ServerUnreachable] when nobody can say.
  Future<bool> isThere(Uri uri) async {
    final ApiResponse(:statusCode) = await _network.send(ApiRequest(method: 'GET', uri: uri, headers: const {}));
    if (statusCode == 200) return true;
    if (ApiException.fromStatus(statusCode, uri.path) case final ServerUnreachable failure) throw failure;
    return false;
  }
}
