import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:web/web.dart' as web;

typedef _Missed = ({web.HTMLImageElement image, web.Element place, Uri uri});

/// Pictures that failed. Those for which the server could not be reached are asked for again once it can be, as by
/// ServerPicture in the client. An image does not say why it failed, so the first in line finds that out for all of them.
class MissedPictures {
  MissedPictures(this._network);

  final ApiTransport _network;
  final _missed = <_Missed>[];
  Timer? _next;

  void add(web.HTMLImageElement image, web.Element place, Uri uri) {
    _missed.add((image: image, place: place, uri: uri));
    _next ??= Timer(retryDelay, () => unawaited(_askAgain()));
  }

  Future<void> _askAgain() async {
    // Whoever has left the page does not wait for any.
    _missed.removeWhere((one) => !one.place.isConnected);
    while (_missed.isNotEmpty) {
      final (:image, :place, :uri) = _missed.first;
      try {
        if (place.isConnected && await _isThere(uri) && place.isConnected) {
          place.appendChild(image);
          image.src = '$uri';
        }
      } on ServerUnreachable {
        _next = Timer(retryDelay, () => unawaited(_askAgain()));
        return;
      }
      _missed.removeAt(0);
    }
    _next = null;
  }

  /// The browser keeps what comes for the image. Throws [ServerUnreachable] when nobody can say.
  Future<bool> _isThere(Uri uri) async {
    final ApiResponse(:statusCode) = await _network.send(ApiRequest(method: 'GET', uri: uri, headers: const {}));
    if (statusCode == 200) return true;
    if (ApiException.fromStatus(statusCode, uri.path) case final ServerUnreachable failure) throw failure;
    return false;
  }
}
