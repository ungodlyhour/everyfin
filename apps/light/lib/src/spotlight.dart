part of 'pages.dart';

/// Above the rows of a page, what the title is about that the highlight stays on, and its picture behind everything.
class _Spotlight {
  _Spotlight(this.page, this.session, {this.summaryOf})
    : _backdrop = Backdrop(page, session),
      _head = _Heading(page.root);

  final Page page;
  final Session session;

  /// What to say in the place of what a title is about.
  final String? Function(BaseItemDto)? summaryOf;
  final Backdrop _backdrop;
  final _Heading _head;
  bool _isFirst = true;

  void follow(BaseItemDto item) {
    page.settling?.cancel();
    if (_isFirst) {
      _isFirst = false;
      _tell(item);
      return _enlarge();
    }
    _backdrop.pause();
    page.settling = Timer(delay('focusDuration'), () {
      _tell(item);
      page.settling = Timer(delay('backdropDelay'), _enlarge);
    });
  }

  void _tell(BaseItemDto item) {
    _head.update(item, session, summary: summaryOf?.call(item));
    _backdrop.show(item.backdrop ?? item.wide);
  }

  void _enlarge() {
    if (page.bar?.focused == false) page.focus?.classList.add('enlarged');
  }

  void dispose() {
    page.settling?.cancel();
    _backdrop.dispose();
  }
}
