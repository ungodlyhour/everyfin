part of 'pages.dart';

/// The pictures of what was on the screen before, for the same ones in its place. They are decoded already, so whatever is
/// made anew with them stands still.
final _carried = _CarriedPictures();

class _CarriedPictures {
  final _images = <String, web.HTMLImageElement>{};

  /// Keeps those in [place] until whatever comes next has been made. What goes from page to page has its own.
  void take(web.Element place) {
    final images = place.querySelectorAll('img');
    for (var i = 0; i < images.length; i++) {
      final image = images.item(i)! as web.HTMLImageElement;
      final address = image.getAttribute('src');
      if (address == null || _images.containsKey(address) || image.closest('.music-strip, .toasts') != null) continue;
      _images[address] = image..setAttribute('data-carried', '');
    }
    scheduleMicrotask(_drop);
  }

  /// The one at [uri], to be used again. Null where there was none.
  web.HTMLImageElement? claim(Uri uri) => _images.remove('$uri')?..removeAttribute('data-carried');

  void _drop() {
    final left = [..._images.values];
    _images.clear();
    for (final image in left) {
      image.removeAttribute('data-carried');
      if (!image.isConnected) image.removeAttribute('src');
    }
  }
}

/// A picture that nobody sees any more takes no memory, unless it is on its way to another place.
void _letGo(web.HTMLImageElement? image) {
  if (image?.hasAttribute('data-carried') == false) image!.removeAttribute('src');
}
