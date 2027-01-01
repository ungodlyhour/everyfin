part of 'pages.dart';

/// Photos at the size of the screen. One that waits beside the one shown is kept as the server sent it, and the browser
/// makes a picture of it only once it is on the page: all pixels of three would be too much for an old TV.
class _PhotoPictures {
  _PhotoPictures(this.session);

  final Session session;
  final _kept = <String, _PhotoPicture>{};
  final _wanted = <String>{};

  /// Returns what went wrong, or null when there is a picture to show.
  Future<PictureProblem?> load(BaseItemDto item) async {
    final art = item.wide;
    if (art == null) return PictureProblem.broken;
    _wanted.add(item.id!);
    final picture = _kept[item.id!] ??= _PhotoPicture(
      art.uriWithin(session.client, width: pixels(widthOf('canvas')), height: pixels(heightOf('canvas'))),
    );
    final problem = await picture.come();
    if (problem == null) return null;
    // The next try has to ask anew, rather than wait for the same answer.
    if (_kept[item.id!] == picture) _drop(item.id!);
    return problem == PictureProblem.broken && await _isServerAway() ? PictureProblem.serverAway : problem;
  }

  /// The browser does not say why a picture did not come.
  Future<bool> _isServerAway() async {
    try {
      await session.client.system.getPublicSystemInfo();
      return false;
    } on ServerUnreachable {
      return true;
    } on ApiException {
      return false;
    }
  }

  /// Null until it is there.
  web.HTMLImageElement? operator [](BaseItemDto item) => switch (_kept[item.id]) {
    final picture? when picture.isHere => picture.image,
    _ => null,
  };

  void keepOnly(Iterable<BaseItemDto> items) {
    _wanted
      ..clear()
      ..addAll([for (final item in items) item.id!]);
    sweep();
  }

  /// The one on the page stays until another has taken its place, and goes with the next call.
  void sweep() => [
    for (final MapEntry(key: id, value: picture) in _kept.entries)
      if (!_wanted.contains(id) && !picture.image.isConnected) id,
  ].forEach(_drop);

  void _drop(String id) => _kept.remove(id)?.drop();

  void close() => keepOnly(const []);
}

class _PhotoPicture {
  _PhotoPicture(Uri uri) {
    image
      ..className = 'whole'
      ..alt = ''
      ..onload = ((web.Event _) => _end(null)).toJS
      ..onerror = ((web.Event _) => _end(PictureProblem.broken)).toJS
      ..src = uri.toString();
  }

  final image = web.HTMLImageElement();
  final _answer = Completer<PictureProblem?>();
  Timer? _limit;
  bool isHere = false;

  /// Returns what went wrong, or null once it is there. When that takes too long the server is taken for away, counted from
  /// the last time that somebody asked.
  Future<PictureProblem?> come() {
    _limit?.cancel();
    if (!_answer.isCompleted) _limit = Timer(delay('pictureLimit'), () => _end(PictureProblem.serverAway));
    return _answer.future;
  }

  void _end(PictureProblem? problem) {
    _limit?.cancel();
    if (_answer.isCompleted) return;
    isHere = problem == null;
    _answer.complete(problem);
  }

  void drop() {
    _limit?.cancel();
    image.removeAttribute('src');
  }
}
