import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:web/web.dart' as web;

import 'session.dart';

/// What there is outside the library for one person, and what they asked for of it. Only our plugin on the server leads
/// there: a page cannot keep a sign-in of its own at the service for requests.
class Outside {
  Outside(this._session, {required bool Function() isKnown, required Logger logger})
    : _isKnown = isKnown,
      _logger = logger;

  final Session _session;
  final bool Function() _isKnown;
  final Logger _logger;

  late final seerr = SeerrConnection(
    plugin: _session.plugin,
    transport: _session.platform.network,
    store: RequestsStore(_session.platform.store),
    account: _session.account,
    client: _session.client,
    own: _session.own,
    profile: _session.profile,
    isKnown: _isKnown,
    logger: _logger,
  );

  late final requests = Requests(
    connection: seerr,
    client: _session.client,
    profile: _session.profile,
    preferences: _session.preferences,
    language: () => reading.value.local,
    now: _session.platform.clock.now,
    logger: _logger,
  );

  late final mixed = MixedSuggestions(
    client: _session.client,
    home: _session.home,
    library: _session.library,
    profile: _session.profile,
    preferences: _session.preferences,
    connection: seerr,
    requests: requests,
    logger: _logger,
  );

  late final discover = Discover(connection: seerr, requests: requests, logger: _logger, mixed: mixed);

  /// What of it belongs on Home, and what has just come.
  late final news = RequestNews(
    discover: discover,
    requests: requests,
    connection: seerr,
    home: _session.home,
    preferences: _session.preferences,
    library: _session.library,
    logger: _logger,
  );

  bool _hasStarted = false;
  bool get hasStarted => _hasStarted;

  bool get isOn => _hasStarted && seerr.state.value == SeerrState.on;

  /// Whether there is a page for it, which says what is wrong if something is.
  bool get hasPlace => _hasStarted && SeerrState.withPage.contains(seerr.state.value);

  /// How many requests wait, for those who decide.
  int get waiting => isOn ? requests.waiting.value : 0;

  /// Asks nobody anything where the server does not offer it. [onChange] hears when the place for it comes, goes or has
  /// another number.
  void start(void Function() onChange) {
    if (_hasStarted) return;
    _hasStarted = true;
    seerr.start();
    void follow(SeerrState state) {
      onChange();
      if (state != SeerrState.on || !_isKnown()) return;
      _stopWaiting ??= requests.waiting.listen((_) => onChange());
      unawaited(requests.countWaiting());
    }

    seerr.state.listen(follow);
    if (isOn) follow(SeerrState.on);
  }

  void Function()? _stopWaiting;

  /// Has [image] show what is at [art]. Our server wants to know who asks, which the source of a picture cannot say.
  /// Where it cannot be reached an image that has its place already comes later, and for any other this throws.
  Future<void> show(web.HTMLImageElement image, Artwork art, int width) async {
    final uri = seerr.pictureUri(art.tag, width: width);
    if (uri == null) return image.remove();
    final place = image.parentElement;
    Future<void> bring() async {
      final xhr = await _ask('$uri');
      // Its card has left the screen meanwhile.
      if (place != null && !place.isConnected) return;
      if (xhr.status == 0 || xhr.status >= 500) throw ServerUnreachable('No picture: ${xhr.status}');
      if (xhr.status != 200) return image.remove();
      if (image.parentElement != place) place?.appendChild(image);
      final source = web.URL.createObjectURL(xhr.response! as web.Blob);
      void release(web.Event _) => web.URL.revokeObjectURL(source);
      image
        ..onload = release.toJS
        ..src = source;
    }

    try {
      await bring();
    } on ServerUnreachable {
      if (place == null) rethrow;
      image.remove();
      _session.platform.missedPictures.add(place, bring);
    }
  }

  Future<web.XMLHttpRequest> _ask(String uri) async {
    final done = Completer<void>();
    final xhr = web.XMLHttpRequest();
    xhr
      ..open('GET', uri)
      ..responseType = 'blob'
      ..setRequestHeader('Authorization', _session.client.authorization)
      ..onloadend = ((web.Event _) => done.complete()).toJS
      ..send();
    await done.future;
    return xhr;
  }
}
