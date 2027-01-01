part of 'pages.dart';

/// Short messages in the corner, whichever page is open. They never take the remote.
class _Toasts {
  final _root = web.document.createElement('div')..className = 'toasts';
  final _shown = <String, web.HTMLElement>{};

  /// A page that opens has the whole screen for itself at first.
  void over(web.Element screen) => screen.appendChild(_root);

  /// A newer one about the same [subject] takes the place of the older one. With a [title], [text] is about that.
  /// Returns its box, for a picture.
  web.HTMLElement show(
    String text, {
    String? title,
    String? icon,
    String subject = 'attempt',
    String time = 'noticeDuration',
  }) {
    remove(subject);
    final toast = _shown[subject] = add(_root, 'recording-notice');
    if (icon != null) add(toast, 'glyph $icon');
    final words = add(toast, 'toast-words');
    if (title != null) add(words, 'type-label', title);
    add(words, title == null ? 'type-label' : 'type-small', text);
    Timer(delay(time), () {
      toast.remove();
      if (_shown[subject] == toast) _shown.remove(subject);
    });
    return toast;
  }

  void remove(String subject) => _shown.remove(subject)?.remove();

  /// For the next person, who has nothing to do with what the one before was told.
  void startOver() {
    _shown.clear();
    _root.textContent = '';
  }
}
