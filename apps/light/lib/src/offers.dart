part of 'pages.dart';

/// What the player offers at the right of the picture: to pass over the intro and the like, to start the next episode, or to
/// stay awake. OfferView in the client. The page says when there is room for it and when it has the remote.
class _Offers {
  _Offers(this.page, this.session, {required this.onAge, web.Element? over, void Function(web.HTMLElement?)? light})
    : _light = light,
      _root = add(over ?? page.root, 'offer')..concealed = true;

  final Page page;
  final Session session;
  final web.HTMLElement _root;
  final void Function(web.HTMLElement?)? _light;

  /// Hears when one to skip has been there for a while. From then on it comes with the controls.
  final Action onAge;
  _Answers? _answers;
  web.HTMLElement? _line;
  web.HTMLElement? _title;
  Offer? _last;
  Timer? _end;
  bool isOld = false;

  QueuePlayer get _player => session.player;
  bool get isShown => !_root.concealed;
  bool get isIn => _answers?.isIn ?? false;

  void hear(Offer? offer) {
    final isSame = offer?.isLike(_last) ?? _last == null;
    _last = offer;
    if (!isSame) {
      _end?.cancel();
      isOld = false;
      if (offer is SkipOffer) _end = Timer(delay('offerTimeout'), _age);
      _draw(offer);
    }
    _tell(offer);
  }

  void _age() {
    isOld = true;
    onAge();
  }

  /// A card takes the place of subtitles, and a button to skip stands beside them.
  void show({required bool isWanted}) {
    final isShown = isWanted && _last != null;
    if (!isShown) leave();
    if (!isShown && this.isShown) _draw(_last);
    _root.concealed = !isShown;
    page.root.classList.toggle('has-card', isShown && _last is! SkipOffer);
  }

  void enter() => _answers?.enter();

  void leave() => _answers?.leave();

  bool press(Key key) => _answers?.press(key) ?? false;

  void _draw(Offer? offer) {
    leave();
    _root.textContent = '';
    _answers = _line = _title = null;
    _Step accept(String label, [String? icon]) =>
        (label: label, icon: icon, choose: () => unawaited(_player.acceptOffer()));
    switch (offer) {
      case null:
        break;
      case SkipOffer(:final segment):
        _answers = _Answers(page, _root, [accept(describeSkip(segment.type), 'next')], isOpenEnded: true);
      case NextOffer(:final item):
        final frame = _drawCard(accept(t('play_now'), 'play'));
        add(frame, 'placeholder glyph movie');
        if (item.wide case final art?) {
          picture(frame, art, session, pixels(widthOf('offerPicture')), pixels(heightOf('offerPicture')));
        }
      case SleepOffer():
        final frame = _drawCard(accept(t('sleep_more', {'count': sleepExtension.inMinutes})));
        frame.classList.add('square');
        add(frame, 'glyph sleep');
    }
  }

  /// Returns the place for the picture.
  web.HTMLElement _drawCard(_Step accept) {
    final card = add(_root, 'offer-card');
    final frame = add(card, 'offer-picture');
    final words = add(card, 'offer-words');
    _line = add(words, 'type-small');
    _title = add(words, 'offer-title type-label');
    _answers = _Answers(page, words, [
      accept,
      (label: t('hide'), icon: null, choose: _player.dismissOffer),
    ], light: _light);
    return frame;
  }

  void _tell(Offer? offer) {
    final (line, title) = switch (offer) {
      NextOffer(:final item, :final secondsLeft) => (describeNext(secondsLeft), captionInSeries(item).title),
      SleepOffer(:final secondsLeft) => (t('sleep_timer'), describeSleepLeft(secondsLeft)),
      _ => ('', ''),
    };
    if (_line case final place?) _write(place, line);
    if (_title case final place?) _write(place, title);
  }

  void dispose() {
    _end?.cancel();
    leave();
    _root.remove();
    page.root.classList.remove('has-card');
  }
}

/// What needs an answer before the video can go on, in the place of the picture: Cover in the client.
class _Cover {
  _Cover(this.page, this.session) : _root = add(page.root, 'between')..concealed = true;

  final Page page;
  final Session session;
  final web.HTMLElement _root;
  late _Answers _answers;
  late web.HTMLElement _heading;

  /// Between two episodes: what comes next, and whether anyone is still there to see it.
  void announce(BaseItemDto next, QueuePlayerState state, {required Action onPlay, required Action onBack}) {
    final isAsking = state.isAskingToGoOn;
    _fill(_root, 'next ${next.id} $isAsking', () {
      _heading = add(_root, isAsking ? 'type-heading' : 'quiet type-heading');
      final frame = add(_root, 'between-picture');
      add(frame, 'placeholder glyph movie');
      if (next.wide case final art?) {
        picture(frame, art, session, pixels(widthOf('announced')), pixels(heightOf('announced')));
      }
      add(_root, 'between-name type-display', next.name ?? '');
      _writeFacts(add(_root, 'facts type-small'), formatFacts(next));
      _answers = _Answers(page, _root, [
        (label: isAsking ? t('keep_watching') : t('play'), icon: 'play', choose: onPlay),
        (label: t('back'), icon: null, choose: onBack),
      ]);
    });
    _root.classList.remove('failed');
    _write(_heading, describeUpNext(state));
    _root.concealed = false;
  }

  /// Why nothing plays, and what may help.
  void fail(String reason, List<_Step> steps) {
    _fill(_root, [reason, for (final step in steps) step.label].join('\n'), () {
      add(_root, 'glyph error');
      add(_root, 'type-heading', reason);
      _answers = _Answers(page, _root, steps);
    });
    _root.classList.add('failed');
    _root.concealed = false;
  }

  void hide() {
    if (_root.concealed) return;
    leave();
    _root.concealed = true;
    _fill(_root, '', () {});
  }

  void enter() => _answers.enter();

  void leave() => _answers.leave();

  void press(Key key) => _answers.press(key);
}
