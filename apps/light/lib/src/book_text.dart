part of 'pages.dart';

typedef _TextPage = LaidPage<_Paragraph>;

/// A paragraph that the browser has put into lines.
class _Paragraph implements LaidText {
  _Paragraph(this.element, this.lineHeight);

  final web.HTMLElement element;
  @override
  final double lineHeight;
  @override
  late final double width = element.offsetWidth.toDouble();
  @override
  late final int lineCount = (element.offsetHeight / lineHeight).round();

  late final _texts = [
    for (var i = 0; i < element.childNodes.length; i++) element.childNodes.item(i)!.firstChild! as web.Text,
  ];
  late final _length = _texts.fold(0, (sum, text) => sum + text.length);
  late final _top = element.getBoundingClientRect().top;
  final _range = web.document.createRange();

  @override
  int startOf(int line) {
    var before = 0, after = _length;
    while (before < after) {
      final middle = (before + after) ~/ 2;
      _lineOf(middle) < line ? before = middle + 1 : after = middle;
    }
    return before;
  }

  /// A break has no place of its own, so it is where the letter before it is.
  int _lineOf(int place) {
    for (var at = place; at >= 0; at--) {
      if (_boxOf(at) case final box?) return ((box.top + box.bottom) / 2 - _top) ~/ (lineHeight * scale);
    }
    return 0;
  }

  web.DOMRect? _boxOf(int place) {
    var at = place;
    for (final text in _texts) {
      if (at < text.length) {
        _range
          ..setStart(text, at)
          ..setEnd(text, at + 1);
        final boxes = _range.getClientRects();
        return boxes.length == 0 ? null : boxes.item(boxes.length - 1);
      }
      at -= text.length;
    }
    return null;
  }
}

/// Puts the text of a book into lines with the letters of everything else, where nobody sees it.
class _Galley {
  _Galley(web.Element screen, this.look, {required this.isRightToLeft}) : _root = add(screen, 'galley');

  final PageLook look;
  final bool isRightToLeft;
  final web.HTMLElement _root;

  _Paragraph set(TextBlock block, {double? width}) {
    final fontSize = look.fontSizeOf(block);
    final lineHeight = (fontSize * look.lineShareOf(block)).roundToDouble();
    final element = add(_root, 'book-text ${block.placement.name}')..dir = isRightToLeft ? 'rtl' : 'ltr';
    for (final TextRun(:text, :isItalic, :isBold, :isSmall) in block.runs) {
      if (text.isEmpty) continue;
      final run = add(element, '', text, 'span');
      if (isItalic) run.style.fontStyle = 'italic';
      if (isBold) run.style.fontWeight = 'var(--title-fontWeight)';
      if (isSmall) {
        run.style
          ..fontSize = '${PageLook.smallShare}em'
          ..lineHeight = '0';
      }
    }
    element.classList.toggle('titled', block.heading > 0);
    element.style
      ..fontSize = '${fontSize}px'
      ..lineHeight = '${lineHeight}px'
      ..width = width == null ? '' : '${width}px';
    return _Paragraph(element, lineHeight);
  }

  void close() => _root.remove();
}

/// Makes the pages of [book] look like this from now on.
PageMaker<_TextPage> _printer(App app, Epub book, PageLook look) => (blocks, {required isRightToLeft}) async {
  await write(app.session!.preferences.typeface.value);
  final galley = _Galley(app.screen, look, isRightToLeft: isRightToLeft);
  try {
    return await PageLayout(book: book, look: look, isRightToLeft: isRightToLeft, set: galley.set).make(blocks);
  } finally {
    galley.close();
  }
};

PageLook _lookOf(Session session) =>
    PageLook(session.books.preferences, width: widthOf('canvas').toDouble(), height: heightOf('canvas').toDouble());

void _placeAt(web.HTMLElement element, PageArea place, {int overhang = 0}) => element.style
  ..left = '${place.left - overhang}px'
  ..top = '${place.top}px'
  ..width = '${place.width + 2 * overhang}px'
  ..height = '${place.height}px';

/// Shows a book of text page by page: TextReader in the client.
class _TextReader extends _Reader {
  _TextReader(super.app, super.session, super.item, super.back, this._reading);

  /// Half a percent of the book each.
  static const _steps = 200;

  final TextReading<_TextPage> _reading;
  late final List<Action> _stops;

  /// Whether the page was read up to, and not just looked at from further away.
  bool _isReadUpTo = false;

  Epub get _book => _reading.book;
  BookPreferences get _preferences => session.books.preferences;

  /// A page counts from its start, but someone who sees the last one has it all.
  double get _shown => _reading.isAtEnd ? 1 : _reading.progress;

  @override
  late final report = session.books.report(item, isFinished: () => _isReadUpTo && _reading.isAtEnd);

  @override
  bool get isMirrored => _book.isRightToLeft;

  @override
  String get detail => describeTextPlace(_shown, _reading.heading);

  @override
  _BookPlaces get places => (
    count: _steps + 1,
    current: (_shown * _steps).round(),
    describe: (step) => describeTextPlace(step / _steps, _reading.headingAt(_book.placeAt(step / _steps))),
    choose: (step) => _goTo(() => _reading.open(_book.placeAt(step / _steps))),
  );

  @override
  List<_ReaderAction> get actions => [
    if (_book.contents.isNotEmpty) (icon: 'contents', label: t('contents'), run: _chooseChapter),
    (icon: 'textSize', label: t('text_and_colours'), run: _chooseLook),
  ];

  @override
  void begin() {
    _stops = [
      _reading.page.listen((_) => _onPage()),
      for (final setting in <Observable<Object?>>[
        _preferences.textSize,
        _preferences.colours,
        _preferences.hasTwoColumns,
      ])
        setting.listen((_) => unawaited(_jump(() => _reading.remake(_printer(app, _book, _lookOf(session)))))),
    ];
    _onPage();
  }

  @override
  void end() {
    for (final stop in _stops) {
      stop();
    }
  }

  @override
  Future<bool> turn(int direction, {required bool isHeld}) {
    _isReadUpTo = true;
    return _reading.turn(direction);
  }

  void _onPage() {
    report.moveTo(textTicks(_reading.progress));
    _drawPage(_reading.page.value!);
    draw();
  }

  Future<void> _goTo(Future<void> Function() go) {
    _isReadUpTo = false;
    return _jump(go);
  }

  /// Shows a page that does not follow from this one. The page shown stays when that fails.
  Future<void> _jump(Future<void> Function() go) async {
    step = null;
    try {
      await go();
    } on Exception catch (error, stack) {
      failTurn(error, stack);
    }
  }

  void _drawPage(_TextPage page) {
    final plates = <_BookPicture>[];
    final look = page.look;
    final sheet = web.document.createElement('div') as web.HTMLElement
      ..className = 'book-sheet of-${look.colours.name}';
    for (final piece in page.pieces) {
      switch (piece) {
        case LinesPiece(:final place, :final paragraph, :final above):
          final lines = add(sheet, 'book-lines');
          _placeAt(lines, place, overhang: size('bookOverhang'));
          final text = paragraph.element.cloneNode(true) as web.HTMLElement;
          text.style.top = '${-above}px';
          lines.appendChild(text);
        case RulePiece(:final place):
          final rule = add(sheet, 'book-rule');
          _placeAt(rule, place);
          for (var i = 0; i < 3; i++) {
            add(rule, 'book-dot');
          }
        case PicturePiece(:final place, :final picture):
          final box = add(sheet, 'book-plate');
          _placeAt(box, place);
          unawaited(_bring(picture, box, look.colours).then(plates.addAll));
      }
    }
    final foot = add(sheet, 'book-foot type-small');
    foot.style
      ..left = '${look.pageArea.left}px'
      ..right = '${look.width - look.singlePage.right}px'
      ..bottom = '${look.footer}px';
    add(foot, 'words', _reading.heading?.label ?? _book.title ?? item.name ?? '');
    add(foot, '', describeReadShare(_shown));
    replace(
      sheet,
      onGone: () {
        for (final plate in plates) {
          plate.letGo();
        }
      },
    );
  }

  /// Unpacked no larger than it is shown, and only while it is.
  Future<List<_BookPicture>> _bring(PictureBlock picture, web.HTMLElement box, PageColours colours) async {
    try {
      final plate = await _BookPicture.unpack(await _book.getPicture(picture.path), (
        width: pixels(box.offsetWidth),
        height: pixels(box.offsetHeight),
      ));
      if (box.isConnected) {
        box.appendChild((plate..standOn(colours)).element);
        return [plate];
      }
      plate.letGo();
    } on Object catch (error, stack) {
      app.platform.log.error('Could not show a picture of a book', error, stack);
      add(box, 'type-small', picture.description);
    }
    return const [];
  }

  void _chooseChapter() {
    final contents = _book.contents;
    final at = switch (_reading.heading) {
      final heading? => contents.indexOf(heading),
      null => 0,
    };
    _Drawer(page).ask(
      t('contents'),
      [
        for (final entry in contents)
          _option('${'\u2003' * entry.depth}${entry.label}', () {
            hide();
            unawaited(_goTo(() => _reading.openEntry(entry)));
          }),
      ],
      chosen: {if (_reading.heading != null) at},
      focus: at,
    );
  }

  void _chooseLook() => _ReaderSettings(
    page,
    t('text_and_colours'),
    (settings) => [
      settings.choice(t('text_size'), _preferences.textSize, TextSize.values, describeTextSize),
      settings.choice(t('page_colours'), _preferences.colours, PageColours.values, describePageColours),
      if (_preferences.canHaveColumns) settings.flag(t('two_columns'), _preferences.hasTwoColumns),
    ],
  ).settle();
}
